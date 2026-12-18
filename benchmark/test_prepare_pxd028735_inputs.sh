#!/usr/bin/env bash
# Hermetic tests for the PXD028735 SoCe input checksum guard.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="${HERE}/prepare_pxd028735_inputs.sh"
EXPECTED="714d53edaf768c5162715cae974cb3fa040477879bd999a45c28c66712a04ca8"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

ROOT="${TMP}/openms"
OUT="${TMP}/out"
BIN="${TMP}/bin"
mkdir -p "${ROOT}/doc/pyopenms/src/data" "${BIN}"
printf 'fixture\n' > "${ROOT}/doc/pyopenms/src/data/18Protein_SoCe_Tr_detergents_trace.fasta"

# The wrapper makes both cases independent of the real OpenMS dataset while
# retaining the production script's checksum command and control flow.
cat > "${BIN}/sha256sum" <<'EOF'
#!/usr/bin/env bash
if [[ "${SOCE_CHECK_CASE:-}" == "mismatch" && "$1" == *18Protein_SoCe_Tr_detergents_trace.fasta ]]; then
  printf '%s  %s\n' 0000000000000000000000000000000000000000000000000000000000000000 "$1"
elif [[ "${SOCE_CHECK_CASE:-}" == "match" && "$1" == *18Protein_SoCe_Tr_detergents_trace.fasta ]]; then
  printf '%s  %s\n' 714d53edaf768c5162715cae974cb3fa040477879bd999a45c28c66712a04ca8 "$1"
else
  /usr/bin/sha256sum "$@"
fi
EOF
chmod +x "${BIN}/sha256sum"

if SOCE_CHECK_CASE=mismatch PXD028735_VERIFY_SOCE_ONLY=1 \
    PATH="${BIN}:${PATH}" bash "${SCRIPT}" "${ROOT}" "${OUT}" >"${TMP}/mismatch.out" 2>"${TMP}/mismatch.err"; then
  echo "FAIL: a mismatched SoCe FASTA was accepted" >&2
  exit 1
fi
grep -q 'sha256 mismatch' "${TMP}/mismatch.err"
[[ ! -e "${OUT}" ]] || {
  echo "FAIL: mismatch created output artifacts" >&2
  exit 1
}

SOCE_CHECK_CASE=match PXD028735_VERIFY_SOCE_ONLY=1 \
  PATH="${BIN}:${PATH}" bash "${SCRIPT}" "${ROOT}" "${OUT}" >"${TMP}/match.out"
grep -q "verified S. cellulosum FASTA sha256: ${EXPECTED}" "${TMP}/match.out"
[[ ! -e "${OUT}" ]] || {
  echo "FAIL: checksum-only test unexpectedly generated benchmark output" >&2
  exit 1
}

echo "PASS: PXD028735 SoCe checksum mismatch is rejected before output, and a matching checksum is accepted"
