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
