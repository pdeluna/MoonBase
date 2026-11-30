// Runs before the emulator test files load.
// GCLOUD_PROJECT gives firebase-admin a project id so it does not ask the
// metadata server which project this is.
// METADATA_SERVER_DETECTION=none skips gcp-metadata's residency probe. That
// probe is what emits MetadataLookupWarning under Jest: the vm cannot serve
// the probe's dynamic import (ERR_VM_DYNAMIC_IMPORT_CALLBACK_MISSING_FLAG).
// GCLOUD_PROJECT alone does not skip the probe.
process.env.GCLOUD_PROJECT = "demo-moonbase";
process.env.METADATA_SERVER_DETECTION = "none";
