# Indexes and the drafts TTL live in infra/firestore.indexes.json (ticket 07), deployed by the Firebase CLI.
resource "google_firestore_database" "default" {
  name                    = "(default)"
  location_id             = var.region # ADR-0006; permanent
  type                    = "FIRESTORE_NATIVE"
  delete_protection_state = "DELETE_PROTECTION_ENABLED"
  deletion_policy         = "ABANDON"

  depends_on = [google_project_service.apis]
}
