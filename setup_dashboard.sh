#!/bin/bash
set -e

cd ~/openclaw-control-panel

mkdir -p templates
mkdir -p static

cat > dashboard.py << 'EOF'
from fastapi import FastAPI, Request, Form
from fastapi.responses import HTMLResponse
from fastapi.staticfiles import StaticFiles
from fastapi.templating import Jinja2Templates
import subprocess

app = FastAPI()

app.mount("/static", StaticFiles(directory="static"), name="static")
templates = Jinja2Templates(directory="templates")

def run_cli(command):
    try:
        result = subprocess.run(
            command, capture_output=True, text=True, check=True
        )
        return result.stdout.splitlines()
    except Exception as e:
        return [f"Error: {e}"]

@app.get("/", response_class=HTMLResponse)
async def home(request: Request):
    agents = run_cli(["openclaw", "agents", "list"])
    return templates.TemplateResponse("index.html", {
        "request": request,
        "agents": agents,
        "message": ""
    })

@app.post("/toggle-turbo")
async def toggle_turbo(request: Request):
    run_cli(["openclaw", "subagents", "toggle-turbo"])
    agents = run_cli(["openclaw", "agents", "list"])
    return templates.TemplateResponse("index.html", {
        "request": request,
        "agents": agents,
        "message": "Turbo toggled!"
    })

@app.post("/stop-all")
async def stop_all(request: Request):
    run_cli(["openclaw", "subagents", "kill-all"])
    agents = run_cli(["openclaw", "agents", "list"])
    return templates.TemplateResponse("index.html", {
        "request": request,
        "agents": agents,
        "message": "All subagents stopped!"
    })

@app.post("/kill-subagent")
async def kill_subagent(request: Request, agent_name: str = Form(...)):
    run_cli(["openclaw", "subagents", "kill", agent_name])
    agents = run_cli(["openclaw", "agents", "list"])
    return templates.TemplateResponse("index.html", {
        "request": request,
        "agents": agents,
        "message": f"Subagent {agent_name} killed!"
    })
EOF

cat > templates/index.html << 'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <title>OpenClaw Dashboard</title>
    <link rel="stylesheet" href="/static/style.css">
</head>
<body>
    <h1>OpenClaw Dashboard</h1>

    <h2>Agents</h2>
    <ul>
        {% for agent in agents %}
            <li>{{ agent }}</li>
        {% endfor %}
    </ul>

    <div class="controls">
        <form method="post" action="/toggle-turbo">
            <button type="submit">Toggle Turbo</button>
        </form>

        <form method="post" action="/stop-all">
            <button type="submit">Stop All Subagents</button>
        </form>

        <form method="post" action="/kill-subagent">
            <input type="text" name="agent_name" placeholder="Subagent name" required>
            <button type="submit">Kill Subagent</button>
        </form>
    </div>

    {% if message %}
        <p class="message">{{ message }}</p>
    {% endif %}
</body>
</html>
EOF

cat > static/style.css << 'EOF'
body {
    font-family: Arial, sans-serif;
    margin: 40px;
    background: #f7f9fc;
    color: #333;
}
h1 {
    color: #1e90ff;
}
.controls form {
    margin-top: 10px;
}
.controls button {
    padding: 8px 12px;
    margin-right: 8px;
    cursor: pointer;
}
.message {
    margin-top: 15px;
    font-weight: bold;
    color: green;
}
EOF

python3 -m venv .venv || true
source .venv/bin/activate
python -m pip install --upgrade pip
pip install fastapi uvicorn python-multipart jinja2 aiofiles

sudo fuser -k 8000/tcp 2>/dev/null || true
uvicorn dashboard:app --host 127.0.0.1 --port 8000 --reload
