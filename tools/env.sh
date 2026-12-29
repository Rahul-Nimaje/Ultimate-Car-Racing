# Reads the settings in .env for the other scripts: . tools/env.sh, from the project folder.
env_file=${ENV_FILE:-.env}
[ -f "$env_file" ] || { echo "Missing $env_file. Copy .env.example to .env and fill it in." >&2; exit 1; }
set -a; . "./$env_file"; set +a
need() {
  for name in "$@"; do
    [ -n "${!name:-}" ] || { echo "$name is empty in $env_file." >&2; exit 1; }
  done
  case "${SUPABASE_PUBLISHABLE_KEY:-}" in
    "" | sb_publishable_*) ;;
    *) echo "SUPABASE_PUBLISHABLE_KEY must start with sb_publishable_. A secret key must never be in the app." >&2; exit 1 ;;
  esac
}
