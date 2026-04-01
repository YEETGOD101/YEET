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
