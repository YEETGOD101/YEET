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
