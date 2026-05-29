from __future__ import annotations

import json
import os
import re
import logging
from collections import Counter
from datetime import datetime
from pathlib import Path
from threading import RLock
from typing import Any, Dict, Iterable, List, Optional, Tuple

import pandas as pd
from flask import Flask, Response, jsonify, render_template, request, send_file


BASE_DIR = Path(__file__).resolve().parent
DATA_DIR = BASE_DIR / "data"
EXPORT_DIR = BASE_DIR / "exports"
ALLOWED_EXTENSIONS = {".xlsx", ".xls", ".csv", ".json"}
ALLOWED_EXCEL_EXTENSIONS = {".xlsx", ".xls"}

logging.basicConfig(level=logging.INFO, format="[%(levelname)s] %(message)s")
logger = logging.getLogger("excel-dashboard")

app = Flask(__name__, template_folder="templates", static_folder="static")
cache_lock = RLock()
cache_state: Dict[str, Any] = {
    "loaded_at": None,
    "files": [],
    "sheets": [],
    "frames": [],
    "data": pd.DataFrame(),
    "summary": {},
}


def ensure_dirs() -> None:
    for folder in [DATA_DIR, EXPORT_DIR]:
        folder.mkdir(parents=True, exist_ok=True)


def normalize_column_name(value: Any) -> str:
    text = str(value).strip().lower()
    text = re.sub(r"[^\w\s-]", "", text, flags=re.UNICODE)
    text = re.sub(r"[\s-]+", "_", text)
    text = re.sub(r"_+", "_", text)
    return text.strip("_") or "column"


def clean_dataframe(df: pd.DataFrame) -> pd.DataFrame:
    cleaned = df.copy()
    cleaned.columns = [normalize_column_name(c) for c in cleaned.columns]
    cleaned = cleaned.dropna(how="all")
    cleaned = cleaned.reset_index(drop=True)
    return cleaned


def is_hidden_path(path: Path) -> bool:
    return path.name.startswith(".")


def list_data_files() -> List[Path]:
    files: List[Path] = []
    if not DATA_DIR.exists():
        logger.info("data directory missing: %s", DATA_DIR)
        return files

    try:
        with os.scandir(DATA_DIR) as entries:
            for entry in entries:
                try:
                    entry_path = Path(entry.path)
                    if entry.is_dir(follow_symlinks=False):
                        logger.info("ignored directory: %s", entry_path.name)
                        continue
                    if entry.is_symlink():
                        logger.info("ignored symlink: %s", entry_path.name)
                        continue
                    if not entry.is_file(follow_symlinks=False):
                        logger.info("ignored non-file entry: %s", entry_path.name)
                        continue
                    if is_hidden_path(entry_path):
                        logger.info("ignored hidden file: %s", entry_path.name)
                        continue
                    if entry_path.suffix.lower() not in ALLOWED_EXTENSIONS:
                        logger.info("ignored unsupported file: %s", entry_path.name)
                        continue
                    files.append(entry_path)
                except OSError as exc:
                    logger.info("ignored entry due to OSError (%s): %s", exc, entry.name)
    except OSError as exc:
        logger.info("could not scan data directory (%s): %s", DATA_DIR, exc)
        return files

    return sorted(files)


def list_excel_files() -> List[Path]:
    return [path for path in list_data_files() if path.suffix.lower() in ALLOWED_EXCEL_EXTENSIONS]


def read_excel_safely(path: Path) -> Dict[str, pd.DataFrame]:
    suffix = path.suffix.lower()
    if suffix not in ALLOWED_EXTENSIONS:
        return {}

    engine = None
    if suffix == ".xlsx":
        engine = "openpyxl"
    elif suffix == ".xls":
        engine = "xlrd"

    try:
        workbook = pd.read_excel(path, sheet_name=None, engine=engine)
    except Exception:
        # Try pandas' automatic engine selection as a fallback.
        workbook = pd.read_excel(path, sheet_name=None)

    if isinstance(workbook, pd.DataFrame):
        return {workbook.attrs.get("sheet_name", "Sheet1"): clean_dataframe(workbook)}

    return {str(sheet_name): clean_dataframe(frame) for sheet_name, frame in workbook.items()}


def read_csv_safely(path: Path) -> Dict[str, pd.DataFrame]:
    try:
        frame = pd.read_csv(path)
        return {"CSV": clean_dataframe(frame)}
    except Exception as exc:
        logger.info("ignored unreadable csv: %s (%s)", path.name, exc)
        return {}


def read_json_safely(path: Path) -> Dict[str, pd.DataFrame]:
    try:
        with path.open("r", encoding="utf-8") as handle:
            payload = json.load(handle)
        if isinstance(payload, list):
            frame = pd.DataFrame(payload)
        elif isinstance(payload, dict):
            frame = pd.DataFrame(payload)
        else:
            frame = pd.DataFrame([{"value": payload}])
        return {"JSON": clean_dataframe(frame)}
    except Exception as exc:
        logger.info("ignored unreadable json: %s (%s)", path.name, exc)
        return {}


def build_global_dataset() -> Dict[str, Any]:
    files = []
    sheets = []
    frames = []

    for file_path in list_data_files():
        try:
            suffix = file_path.suffix.lower()
            if suffix in ALLOWED_EXCEL_EXTENSIONS:
                workbook = read_excel_safely(file_path)
            elif suffix == ".csv":
                workbook = read_csv_safely(file_path)
            elif suffix == ".json":
                workbook = read_json_safely(file_path)
            else:
                logger.info("ignored unsupported file during load: %s", file_path.name)
                continue
        except Exception as exc:
            files.append({
                "file_name": file_path.name,
                "file_path": str(file_path),
                "status": "error",
                "error": str(exc),
            })
            continue

        files.append({
            "file_name": file_path.name,
            "file_path": str(file_path),
            "status": "ok",
            "sheet_count": len(workbook),
            "file_type": file_path.suffix.lower().lstrip("."),
        })

        for sheet_name, frame in workbook.items():
            annotated = frame.copy()
            annotated["source_file"] = file_path.name
            annotated["source_sheet"] = sheet_name
            frames.append(annotated)
            sheets.append({
                "source_file": file_path.name,
                "source_sheet": sheet_name,
                "rows": int(len(frame)),
                "columns": list(frame.columns),
            })

    if frames:
        merged = pd.concat(frames, ignore_index=True, sort=False)
    else:
        merged = pd.DataFrame(columns=["source_file", "source_sheet"])

    summary = build_summary(merged, files, sheets)
    return {
        "loaded_at": datetime.utcnow().isoformat(timespec="seconds") + "Z",
        "files": files,
        "sheets": sheets,
        "frames": frames,
        "data": merged,
        "summary": summary,
    }


def build_summary(df: pd.DataFrame, files: List[Dict[str, Any]], sheets: List[Dict[str, Any]]) -> Dict[str, Any]:
    columns = list(df.columns)
    missing = {col: int(df[col].isna().sum()) for col in columns}
    duplicates = int(df.duplicated().sum()) if not df.empty else 0
    dtypes = {col: str(df[col].dtype) for col in columns}

    return {
        "loaded_at": datetime.utcnow().isoformat(timespec="seconds") + "Z",
        "total_rows": int(len(df)),
        "total_files": int(len(files)),
        "total_sheets": int(len(sheets)),
        "columns": columns,
        "missing_values_by_column": missing,
        "duplicates_detected": duplicates,
        "dtypes": dtypes,
    }


def refresh_cache() -> Dict[str, Any]:
    with cache_lock:
        state = build_global_dataset()
        cache_state.update(state)
        return state


def get_cached_data() -> pd.DataFrame:
    if cache_state["data"].empty and not cache_state["files"]:
        refresh_cache()
    return cache_state["data"]


def dataframe_to_records(df: pd.DataFrame) -> List[Dict[str, Any]]:
    records = df.where(pd.notna(df), None).to_dict(orient="records")
    for row in records:
        for key, value in list(row.items()):
            if isinstance(value, (pd.Timestamp, datetime)):
                row[key] = value.isoformat()
            elif isinstance(value, (float, int)) and pd.isna(value):
                row[key] = None
    return records


def parse_limit(default: int = 10) -> int:
    try:
        return max(1, min(100, int(request.args.get("limit", default))))
    except Exception:
        return default


def get_column_series(df: pd.DataFrame, column: str) -> Optional[pd.Series]:
    if column not in df.columns:
        return None
    return df[column]


@app.before_request
def ensure_cache_initialized() -> None:
    with cache_lock:
        if cache_state["loaded_at"] is None:
            refresh_cache()


@app.route("/")
def index() -> str:
    return render_template("index.html")


@app.route("/api/files")
def api_files():
    return jsonify(cache_state["files"])


@app.route("/api/sheets")
def api_sheets():
    return jsonify(cache_state["sheets"])


@app.route("/api/data")
def api_data():
    df = get_cached_data()
    return jsonify({
        "count": int(len(df)),
        "columns": list(df.columns),
        "data": dataframe_to_records(df),
    })


@app.route("/api/summary")
def api_summary():
    return jsonify(cache_state["summary"])


@app.route("/api/by-source")
def api_by_source():
    df = get_cached_data()
    if "source_file" not in df.columns:
        return jsonify([])
    counts = (
        df.groupby("source_file", dropna=False)
        .size()
        .reset_index(name="row_count")
        .sort_values("row_count", ascending=False)
    )
    return jsonify(dataframe_to_records(counts))


@app.route("/api/top")
def api_top():
    column = normalize_column_name(request.args.get("column", ""))
    limit = parse_limit()
    df = get_cached_data()
    if column not in df.columns:
        return jsonify({"column": column, "items": []})
    series = df[column].fillna("(missing)").astype(str)
    top = series.value_counts().head(limit).reset_index()
    top.columns = ["value", "count"]
    return jsonify({"column": column, "items": dataframe_to_records(top)})


@app.route("/api/filter")
def api_filter():
    column = normalize_column_name(request.args.get("column", ""))
    value = request.args.get("value", "")
    df = get_cached_data()
    if column not in df.columns:
        return jsonify({"count": 0, "data": []})
    filtered = df[df[column].astype(str).str.contains(re.escape(value), case=False, na=False)] if value else df[df[column].isna()]
    return jsonify({
        "count": int(len(filtered)),
        "data": dataframe_to_records(filtered),
    })


@app.route("/api/search")
def api_search():
    query = request.args.get("q", "").strip()
    df = get_cached_data()
    if not query:
        return jsonify({"count": 0, "data": []})
    mask = pd.Series(False, index=df.index)
    query_lower = query.lower()
    for column in df.columns:
        mask = mask | df[column].astype(str).str.lower().str.contains(re.escape(query_lower), na=False)
    results = df[mask]
    return jsonify({"count": int(len(results)), "data": dataframe_to_records(results)})


@app.route("/api/numeric-stats")
def api_numeric_stats():
    column = normalize_column_name(request.args.get("column", ""))
    df = get_cached_data()
    series = get_column_series(df, column)
    if series is None:
        return jsonify({"column": column, "error": "column_not_found"})
    numeric = pd.to_numeric(series, errors="coerce").dropna()
    if numeric.empty:
        return jsonify({"column": column, "error": "no_numeric_data"})
    return jsonify({
        "column": column,
        "count": int(numeric.count()),
        "min": float(numeric.min()),
        "max": float(numeric.max()),
        "mean": float(numeric.mean()),
        "median": float(numeric.median()),
        "sum": float(numeric.sum()),
    })


@app.route("/api/date-stats")
def api_date_stats():
    date_column = normalize_column_name(request.args.get("date_column", ""))
    df = get_cached_data()
    series = get_column_series(df, date_column)
    if series is None:
        return jsonify({"date_column": date_column, "error": "column_not_found"})
    parsed = pd.to_datetime(series, errors="coerce")
    valid = df.loc[parsed.notna()].copy()
    valid["_parsed_date"] = parsed.dropna()
    if valid.empty:
        return jsonify({"date_column": date_column, "error": "no_date_data"})

    valid["date"] = valid["_parsed_date"].dt.date.astype(str)
    daily = valid.groupby("date").size().reset_index(name="count")
    return jsonify({
        "date_column": date_column,
        "min_date": valid["_parsed_date"].min().isoformat(),
        "max_date": valid["_parsed_date"].max().isoformat(),
        "daily_counts": dataframe_to_records(daily),
    })


@app.route("/api/export/csv")
def api_export_csv():
    df = get_cached_data()
    out = EXPORT_DIR / "export-latest.csv"
    df.to_csv(out, index=False, encoding="utf-8-sig")
    return send_file(out, as_attachment=True, download_name=out.name, mimetype="text/csv")


@app.route("/api/export/json")
def api_export_json():
    df = get_cached_data()
    out = EXPORT_DIR / "export-latest.json"
    with out.open("w", encoding="utf-8") as handle:
        json.dump(dataframe_to_records(df), handle, ensure_ascii=False, indent=2)
    return send_file(out, as_attachment=True, download_name=out.name, mimetype="application/json")


@app.route("/api/refresh", methods=["GET"])
def api_refresh():
    state = refresh_cache()
    summary = state["summary"]
    return jsonify({
        "status": "success",
        "files_loaded": int(summary["total_files"]),
        "rows_loaded": int(summary["total_rows"]),
        "columns": int(len(summary["columns"])),
        "duplicates": int(summary["duplicates_detected"]),
        "new_data_detected": bool(summary["total_rows"] > 0),
    })


if __name__ == "__main__":
    ensure_dirs()
    refresh_cache()
    port = int(os.environ.get("PORT", "5000"))
    app.run(host="127.0.0.1", port=port, debug=False)
