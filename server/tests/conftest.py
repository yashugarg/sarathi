import os

# Unit tests never touch Firestore or a real model; set before sarathi.main is imported.
os.environ.setdefault("STORE_BACKEND", "memory")
os.environ.setdefault("VOICE_PROVIDER", "none")
