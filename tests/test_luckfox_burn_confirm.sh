#!/usr/bin/env bash
#
# Tests the confirmation build-local.sh demands before it builds a loader that burns
# the secure-boot fuse (confirm_fit_burn), and that a normal build undoes the arming an
# earlier one left in the reused SDK checkout (arm_fit_burn_key_hash).
#
# Run: bash tests/test_luckfox_burn_confirm.sh
set -o errexit -o pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="${repo_dir}/opt/luckfox/build-local.sh"
token="I-UNDERSTAND-THIS-BURNS-A-FUSE"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
fails=0

# Only the functions: running the script would start a build
{
  echo 'set -e'
  echo 'print_success() { echo "S $1"; }; print_warning() { echo "W $1"; }'
  echo 'print_error() { echo "E $1"; }; print_step() { echo "I $1"; }'
  echo "SCRIPT_DIR='${repo_dir}/opt/luckfox'"
  grep '^FIT_BURN_TOKEN=' "${script}"
  sed -n '/^confirm_fit_burn() {/,/^}/p;/^arm_fit_burn_key_hash() {/,/^}/p;/^apply_fit_signature_config() {/,/^}/p' "${script}"
  echo '"$@"; echo REACHED'
} > "${tmp}/funcs.sh"

fresh() {   # a new work dir with an SDK checkout; optional key to leave in it
  work="$(mktemp -d "${tmp}/work.XXXX")"
  uboot="${work}/luckfox-pico/sysdrv/source/uboot/u-boot"
  mkdir -p "${uboot}/keys"
  printf '%s\n' 'pack_fit_image() {' '    ${SCRIPT_FIT} ${ARG_LIST_FIT} --chip ${RKCHIP_LABEL}' '}' > "${uboot}/make.sh"
  [ -z "${1:-}" ] || cp "$1" "${uboot}/keys/dev.key"
}
run() { env WORK_DIR="${work}" "$@" < /dev/null 2>&1 || true; }
check() {   # <description> <yes|no: must continue> <text that must appear> <output>
  local got=no; case "$4" in *REACHED*) got=yes ;; esac
  if [ "${got}" = "$2" ] && [[ "$4" == *"$3"* ]]; then printf '  ok   %s\n' "$1"
  else printf '  FAIL %s\n%s\n' "$1" "$4"; fails=$((fails + 1)); fi
}

mkdir "${tmp}/own"; echo own > "${tmp}/own/dev.key"
public="${repo_dir}/opt/luckfox/secure-boot/dev-keys/dev.key"
burn=(SEEDSIGNER_FIT_SIGNATURE=1 SEEDSIGNER_FIT_BURN_KEY_HASH=1)
sh=(bash "${tmp}/funcs.sh")

echo "== confirmation"
fresh
check "normal builds aren't asked" yes "" "$(run SEEDSIGNER_FIT_SIGNATURE=1 "${sh[@]}" confirm_fit_burn)"
check "no terminal, no token: refused" no "not confirmed" "$(run "${burn[@]}" "${sh[@]}" confirm_fit_burn)"
check "wrong token: refused" no "not confirmed" "$(run "${burn[@]}" SEEDSIGNER_SB_CONFIRM=yes "${sh[@]}" confirm_fit_burn)"
check "token: warns about the public dev key" yes "PUBLIC dev key" \
  "$(run "${burn[@]}" SEEDSIGNER_SB_CONFIRM=${token} "${sh[@]}" confirm_fit_burn)"
out="$(run "${burn[@]}" SEEDSIGNER_SB_CONFIRM=${token} SEEDSIGNER_FIT_KEY_DIR="${tmp}/own" "${sh[@]}" confirm_fit_burn)"
check "own key: named in the warning" yes "${tmp}/own/dev.key" "${out}"
case "${out}" in *PUBLIC*) echo "  FAIL own key called public"; fails=$((fails + 1)) ;; esac
check "key dir without a key: refused" no "no dev.key" \
  "$(run "${burn[@]}" SEEDSIGNER_SB_CONFIRM=${token} SEEDSIGNER_FIT_KEY_DIR=/nonexistent "${sh[@]}" confirm_fit_burn)"

if command -v script >/dev/null; then
  prompt() { printf '%s\n' "$1" | WORK_DIR="${work}" script -qec \
    "env ${burn[*]} bash ${tmp}/funcs.sh confirm_fit_burn" /dev/null 2>&1 || true; }
  check "terminal: typing the token continues" yes "Type ${token}" "$(prompt "${token}")"
  check "terminal: anything else is refused" no "not confirmed" "$(prompt y)"
else
  echo "  skip prompt tests: no script(1)"
fi

echo "== key left in the SDK checkout by an earlier build"
fresh "${public}"
check "differs from the supplied key: refused" no "different key" \
  "$(run "${burn[@]}" SEEDSIGNER_SB_CONFIRM=${token} SEEDSIGNER_FIT_KEY_DIR="${tmp}/own" "${sh[@]}" confirm_fit_burn)"
fresh "${tmp}/own/dev.key"
check "same as the supplied key: fine" yes "ONLY boot" \
  "$(run "${burn[@]}" SEEDSIGNER_SB_CONFIRM=${token} SEEDSIGNER_FIT_KEY_DIR="${tmp}/own" "${sh[@]}" confirm_fit_burn)"

echo "== arming"
fresh
cp "${uboot}/make.sh" "${tmp}/pristine"
check "refused without the token" no "not confirmed" "$(run "${burn[@]}" "${sh[@]}" arm_fit_burn_key_hash "${uboot}")"
check "and make.sh is untouched" yes "" "$(cmp "${uboot}/make.sh" "${tmp}/pristine" && echo REACHED)"
check "with the token" yes "armed:" \
  "$(run "${burn[@]}" SEEDSIGNER_SB_CONFIRM=${token} "${sh[@]}" arm_fit_burn_key_hash "${uboot}")"
check "make.sh carries the flag" yes "" "$(grep -q 'LABEL} --burn-key-hash$' "${uboot}/make.sh" && echo REACHED)"
check "the next normal build disarms it" yes "disarmed" \
  "$(run SEEDSIGNER_FIT_SIGNATURE=1 "${sh[@]}" arm_fit_burn_key_hash "${uboot}")"
check "make.sh is pristine again" yes "" "$(cmp "${uboot}/make.sh" "${tmp}/pristine" && echo REACHED)"

run "${burn[@]}" SEEDSIGNER_SB_CONFIRM=${token} "${sh[@]}" arm_fit_burn_key_hash "${uboot}" > /dev/null
check "an unsigned build disarms it too" yes "disarmed" \
  "$(run SEEDSIGNER_FIT_SIGNATURE=0 SEEDSIGNER_FIT_BURN_KEY_HASH=1 "${sh[@]}" apply_fit_signature_config)"
check "make.sh is pristine after that" yes "" "$(cmp "${uboot}/make.sh" "${tmp}/pristine" && echo REACHED)"

[ "${fails}" -eq 0 ] || { echo "${fails} failure(s)"; exit 1; }
echo "all passed"
