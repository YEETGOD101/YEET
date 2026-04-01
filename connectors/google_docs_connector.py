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
