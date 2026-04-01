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
