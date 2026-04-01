#!/usr/bin/env bash
set -euo pipefail

BASE="$HOME/openclaw-control-panel"
CONNECTORS="$BASE/connectors"
LOGS="$BASE/logs"

mkdir -p "$CONNECTORS" "$LOGS"

cat > "$CONNECTORS/__init__.py" <<'PY'
# connectors package
PY

cat > "$BASE/planner.py" <<'PY'
def choose_connector(task: dict) -> str:
    platform = task.get("platform", "").lower()

    if platform == "google_docs":
        return "google_docs"
    if platform == "google_slides":
        return "google_slides"
    if platform == "canva":
        return "canva"
    if platform in {"word", "docx", "microsoft"}:
        return "ms_graph"

    raise ValueError(f"Unsupported task platform: {platform}")
PY

cat > "$CONNECTORS/google_docs_connector.py" <<'PY'
import subprocess

class GoogleDocsConnector:
    def copy_doc_via_browser(self, doc_url: str, copy_name: str) -> bool:
        prompt = f"""
Use browser interaction only.
Goal: make a copy of a Google Doc cleanly.

Workflow:
1. Open this Google Doc: {doc_url}
2. Wait until the editor fully loads.
3. Confirm the page is a Google Doc editor before acting.
4. Open File.
5. Click "Make a copy".
6. Wait for the copy dialog.
7. Clear the existing title field.
8. Type this exact copy name: {copy_name}
9. Confirm the copy.
10. Report success or failure.

Rules:
- Do not type into the document body during copy flow.
- Do not interact until the correct dialog is visible.
- If the dialog is not visible, stop and report the blocker.
"""
        result = subprocess.run(
            ["openclaw", "agent", "--agent", "main", "--message", prompt],
            capture_output=True, text=True
        )
        print(result.stdout)
        return result.returncode == 0

    def edit_doc_via_browser(self, doc_url: str, text_to_insert: str) -> bool:
        prompt = f"""
Use browser interaction only.
Goal: insert content into the actual editable body of a Google Doc.

Workflow:
1. Open this Google Doc: {doc_url}
2. Wait until the editor fully loads.
3. Confirm the page is editable.
4. Click inside the document body, not toolbar/search/title.
5. Verify the caret is inside the body before typing.
6. Insert this text exactly:

{text_to_insert}

7. Report success or failure.

Rules:
- Do not type until the caret is in the body.
- If focus lands in the wrong place, correct it first.
- Preserve line breaks.
"""
        result = subprocess.run(
            ["openclaw", "agent", "--agent", "main", "--message", prompt],
            capture_output=True, text=True
        )
        print(result.stdout)
        return result.returncode == 0
PY

cat > "$CONNECTORS/google_slides_connector.py" <<'PY'
import subprocess

class GoogleSlidesConnector:
    def copy_slides_via_browser(self, slides_url: str, copy_name: str) -> bool:
        prompt = f"""
Use browser interaction only.
Goal: make a copy of a Google Slides deck cleanly.

Workflow:
1. Open this Google Slides file: {slides_url}
2. Wait until the editor fully loads.
3. Confirm the page is a Slides editor.
4. Open File.
5. Click "Make a copy".
6. Choose "Entire presentation" if shown.
7. Wait for the title dialog.
8. Clear the existing title.
9. Type this exact copy name: {copy_name}
10. Confirm the copy.
11. Report success or failure.

Rules:
- Do not click slide canvas while trying to rename the copy.
- Only type into the visible copy-title field.
"""
        result = subprocess.run(
            ["openclaw", "agent", "--agent", "main", "--message", prompt],
            capture_output=True, text=True
        )
        print(result.stdout)
        return result.returncode == 0

    def replace_text_via_browser(self, slides_url: str, old_text: str, new_text: str) -> bool:
        prompt = f"""
Use browser interaction only.
Goal: replace text in Google Slides safely.

Workflow:
1. Open this Google Slides file: {slides_url}
2. Wait until the editor fully loads.
3. Open Find and replace if available.
4. Replace this text: {old_text}
5. With this text: {new_text}
6. Report success or failure.

Rules:
- Verify the correct dialog is open before typing.
- Do not type onto the slide canvas unless intended.
"""
        result = subprocess.run(
            ["openclaw", "agent", "--agent", "main", "--message", prompt],
            capture_output=True, text=True
        )
        print(result.stdout)
        return result.returncode == 0
PY

cat > "$CONNECTORS/canva_connector.py" <<'PY'
import subprocess

class CanvaConnector:
    def copy_design_via_browser(self, design_url: str, copy_name: str) -> bool:
        prompt = f"""
Use browser interaction only.
Goal: duplicate a Canva design cleanly.

Workflow:
1. Open this Canva design: {design_url}
2. Wait until the editor fully loads.
3. Confirm the page is the Canva editor.
4. Find Duplicate / Make a copy / Duplicate design.
5. Create a copy named: {copy_name}
6. Report success or failure.

Rules:
- Do not type into the canvas.
- Only type into a rename field when that field is visible and focused.
"""
        result = subprocess.run(
            ["openclaw", "agent", "--agent", "main", "--message", prompt],
            capture_output=True, text=True
        )
        print(result.stdout)
        return result.returncode == 0
PY

cat > "$CONNECTORS/ms_graph_connector.py" <<'PY'
from pathlib import Path
from docx import Document

class MSGraphConnector:
    def copy_docx_local(self, src_path: str, dest_path: str) -> bool:
        src = Path(src_path)
        dest = Path(dest_path)
        if not src.exists():
            return False
        dest.write_bytes(src.read_bytes())
        return True

    def replace_text_docx_local(self, file_path: str, replacements: dict[str, str]) -> bool:
        doc = Document(file_path)

        for paragraph in doc.paragraphs:
            for old, new in replacements.items():
                if old in paragraph.text:
                    paragraph.text = paragraph.text.replace(old, new)

        for table in doc.tables:
            for row in table.rows:
                for cell in row.cells:
                    for old, new in replacements.items():
                        if old in cell.text:
                            cell.text = cell.text.replace(old, new)

        doc.save(file_path)
        return True
PY

cat > "$BASE/requirements.txt" <<'TXT'
requests
python-docx
TXT

cat > "$BASE/task_queue.json" <<'JSON'
{
  "queue": [],
  "in_progress": [],
  "completed": [],
  "failed": []
}
JSON

cat > "$BASE/state.json" <<'JSON'
{
  "initialized": false
}
JSON

cat > "$BASE/controller.py" <<'PY'
import json
import os
import subprocess
import sys
import time
from datetime import datetime

from planner import choose_connector
from connectors.google_docs_connector import GoogleDocsConnector
from connectors.google_slides_connector import GoogleSlidesConnector
from connectors.canva_connector import CanvaConnector
from connectors.ms_graph_connector import MSGraphConnector

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
STATE_FILE = os.path.join(BASE_DIR, "state.json")
QUEUE_FILE = os.path.join(BASE_DIR, "task_queue.json")

OVERLORD_CONFIG = {
    "platforms": {
        "canvas": "https://mcpsmd.instructure.com/",
        "synergy": "https://md-mcps-psv.edupoint.com/",
        "edmentum": "https://auth.edmentum.com/elf/login",
    },
    "target_classes": {
        "canvas": [
            "Hon Modern World B-Obando-S2-2026",
            "International Business-DeMember-S2-2026",
            "Law-Herbert-S2-2026",
            "Spanish 2B-Ledet-S2-2026",
        ],
        "edmentum": [
            "HHT English 11B MP3",
            "2026 HHT Physics B - Q3 Johnson",
            "HHT - Precalculus B - Huband 2025-26",
        ],
    },
    "log_files": {
        "operation_log": os.path.join(BASE_DIR, "logs", "operation_log.txt"),
        "shortcuts_tips": os.path.join(BASE_DIR, "logs", "shortcuts_tips.txt"),
        "error_log": os.path.join(BASE_DIR, "logs", "error_log.txt"),
        "learning_memory": os.path.join(BASE_DIR, "logs", "learning_memory.txt"),
    },
    "openclaw_timeout_seconds": int(os.getenv("OPENCLAW_TIMEOUT_SECONDS", "600")),
    "openclaw_binary_path": os.getenv("OPENCLAW_BINARY_PATH", "openclaw"),
    "agent_name": os.getenv("OPENCLAW_AGENT_NAME", "main"),
    "max_retries": int(os.getenv("OPENCLAW_MAX_RETRIES", "1")),
    "retry_delay_seconds": int(os.getenv("OPENCLAW_RETRY_DELAY_SECONDS", "15")),
    "dry_run": os.getenv("OVERLORD_DRY_RUN", "false").lower() == "true",
}

def load_json(file_path, default=None):
    try:
        with open(file_path, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return default if default is not None else {}

def save_json(file_path, data):
    tmp_path = f"{file_path}.tmp"
    with open(tmp_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
    os.replace(tmp_path, file_path)

def log_action(action_type, details):
    timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    line = f"[{timestamp}] {action_type}: {details}\n"
    try:
        with open(OVERLORD_CONFIG["log_files"]["operation_log"], "a", encoding="utf-8") as f:
            f.write(line)
    except Exception as e:
        print(f"Failed to write operation log: {e}")

def log_error(details):
    timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    line = f"[{timestamp}] ERROR: {details}\n"
    try:
        with open(OVERLORD_CONFIG["log_files"]["error_log"], "a", encoding="utf-8") as f:
            f.write(line)
    except Exception as e:
        print(f"Failed to write error log: {e}")

def set_state(**kwargs):
    state = load_json(STATE_FILE, {})
    state.update(kwargs)
    save_json(STATE_FILE, state)

def check_openclaw_binary():
    try:
        which_cmd = "where" if sys.platform == "win32" else "which"
        result = subprocess.run(
            [which_cmd, OVERLORD_CONFIG["openclaw_binary_path"]],
            capture_output=True,
            text=True,
            check=True,
        )
        log_action("SYSTEM_CHECK", f"OpenClaw binary found at: {result.stdout.strip()}")
        return True
    except Exception:
        log_error(f"OpenClaw binary not found at '{OVERLORD_CONFIG['openclaw_binary_path']}'")
        return False

def browser_preflight():
    checks = [
        [OVERLORD_CONFIG["openclaw_binary_path"], "status"],
        [OVERLORD_CONFIG["openclaw_binary_path"], "gateway", "status"],
        [OVERLORD_CONFIG["openclaw_binary_path"], "browser", "status"],
    ]
    for cmd in checks:
        try:
            result = subprocess.run(cmd, capture_output=True, text=True, timeout=30, check=False)
            output = (result.stdout or "") + ("\n" + result.stderr if result.stderr else "")
            if result.returncode != 0:
                log_error(f"Preflight failed: {' '.join(cmd)} :: {output[-1000:]}")
                return False
        except Exception as e:
            log_error(f"Preflight exception for {' '.join(cmd)}: {e}")
            return False
    return True

def should_retry_output(output: str) -> bool:
    low = output.lower()
    retry_signals = [
        "timed out",
        "gatewayclientrequesterror",
        "unknown method",
        "connection refused",
        "browser not running",
        "temporary failure",
        "network error",
    ]
    return any(sig in low for sig in retry_signals)

def run_document_task(task: dict) -> dict:
    connector_name = choose_connector(task)

    if connector_name == "google_docs":
        connector = GoogleDocsConnector()
        if task["action"] == "copy":
            ok = connector.copy_doc_via_browser(task["url"], task["copy_name"])
            return {"status": "success" if ok else "failed"}
        if task["action"] == "edit":
            ok = connector.edit_doc_via_browser(task["url"], task["text"])
            return {"status": "success" if ok else "failed"}

    elif connector_name == "google_slides":
        connector = GoogleSlidesConnector()
        if task["action"] == "copy":
            ok = connector.copy_slides_via_browser(task["url"], task["copy_name"])
            return {"status": "success" if ok else "failed"}
        if task["action"] == "replace_text":
            ok = connector.replace_text_via_browser(task["url"], task["old_text"], task["new_text"])
            return {"status": "success" if ok else "failed"}

    elif connector_name == "canva":
        connector = CanvaConnector()
        if task["action"] == "copy":
            ok = connector.copy_design_via_browser(task["url"], task["copy_name"])
            return {"status": "success" if ok else "failed"}

    elif connector_name == "ms_graph":
        connector = MSGraphConnector()
        if task["action"] == "copy_docx_local":
            ok = connector.copy_docx_local(task["src_path"], task["dest_path"])
            return {"status": "success" if ok else "failed"}
        if task["action"] == "replace_text_docx_local":
            ok = connector.replace_text_docx_local(task["file_path"], task["replacements"])
            return {"status": "success" if ok else "failed"}

    raise ValueError(f"Unsupported document task: {task}")

def run_openclaw_message(prompt):
    cmd = [
        OVERLORD_CONFIG["openclaw_binary_path"],
        "agent",
        "--agent",
        OVERLORD_CONFIG["agent_name"],
        "--message",
        prompt,
    ]
    try:
        result = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=OVERLORD_CONFIG["openclaw_timeout_seconds"],
            check=False,
        )
        stdout = result.stdout or ""
        stderr = result.stderr or ""
        combined = stdout + ("\n" + stderr if stderr else "")
        return {
            "returncode": result.returncode,
            "stdout": stdout,
            "stderr": stderr,
            "output": combined.strip(),
        }
    except Exception as e:
        return {"returncode": -1, "stdout": "", "stderr": str(e), "output": str(e)}

def run_task(task):
    print(f"\n[Operation Overlord] Running task: {task}\n")
    log_action("TASK_START", json.dumps(task))
    set_state(last_status="running", last_task=task, timestamp=datetime.now().isoformat())

    if task.get("type") == "document_api":
        try:
            result = run_document_task(task)
            set_state(
                last_status=result.get("status", "unknown"),
                last_task=task,
                last_output=json.dumps(result, indent=2),
                completed_at=datetime.now().isoformat(),
            )
            print(result)
            return result.get("status") == "success"
        except Exception as e:
            log_error(str(e))
            set_state(
                last_status="failed",
                last_task=task,
                last_output=str(e),
                completed_at=datetime.now().isoformat(),
            )
            print(f"Document task failed: {e}")
            return False

    prompt = f"""
Use browser tooling to inspect and report on this task:
{json.dumps(task, indent=2)}
"""

    if OVERLORD_CONFIG["dry_run"]:
        print("[Operation Overlord] DRY RUN MODE")
        print(prompt)
        return True

    attempt = 0
    last_result = None

    while attempt <= OVERLORD_CONFIG["max_retries"]:
        attempt += 1
        result = run_openclaw_message(prompt)
        last_result = result

        cli_success = result["returncode"] == 0
        retryable = should_retry_output(result["output"])

        if cli_success:
            print(result["output"])
            set_state(
                last_status="success",
                last_task=task,
                last_output=result["output"][-4000:],
                completed_at=datetime.now().isoformat(),
                attempts=attempt,
            )
            return True

        if attempt <= OVERLORD_CONFIG["max_retries"] and retryable:
            time.sleep(OVERLORD_CONFIG["retry_delay_seconds"])
        else:
            break

    set_state(
        last_status="failed",
        last_task=task,
        last_output=(last_result["output"] if last_result else "")[-4000:],
        completed_at=datetime.now().isoformat(),
        attempts=attempt,
    )
    print("[Operation Overlord] Task failed.")
    print(last_result["output"] if last_result else "No output")
    return False

def initialize_operation_overlord():
    print("[Operation Overlord] Initiating system check...")
    os.makedirs(os.path.join(BASE_DIR, "logs"), exist_ok=True)

    if not check_openclaw_binary():
        print("[Operation Overlord] OpenClaw binary not found.")
        return False

    if not browser_preflight():
        print("[Operation Overlord] Browser/gateway preflight failed.")
        return False

    print("[Operation Overlord] Ready for commands")
    return True

if __name__ == "__main__":
    state = load_json(STATE_FILE, {})
    if not state:
        save_json(STATE_FILE, {"initialized": datetime.now().isoformat()})

    if initialize_operation_overlord():
        print("[Operation Overlord] Framework ready.")
    else:
        print("[Operation Overlord] System initialization failed - aborting")
PY

echo "Setup complete."
echo "Next:"
echo "1) cd ~/openclaw-control-panel"
echo "2) source .venv/bin/activate"
echo "3) pip install -r requirements.txt"
echo "4) python controller.py"
