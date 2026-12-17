#!/bin/bash
set -euo pipefail
server="$PWD/target/registry"
hl="$(cd ../hilen && pwd)/target/self-host/hl"
work=$(mktemp -d)
cleanup() {
    if [[ -n ${pid:-} ]]; then
        kill "$pid" || true
        wait "$pid" || true
    fi
    rm -rf "$work"
}
trap cleanup EXIT
cd "$work"
mkdir bin geo app
export HOME="$work" XDG_CACHE_HOME="$work/cache" GITHUB_CLIENT_ID=fixture
export HILEN_REGISTRY=https://registry.invalid SIGNING_SEED=9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60
{ printf "registry ssh-ed25519 "; printf "0000000b7373682d6564323535313900000020d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a" | xxd -r -p | base64; } > allowed
cat > bin/curl <<'SH'
#!/bin/bash
set -eu
case "${!#}" in
    https://github.com/login/device/code) echo '{"device_code":"test-device","user_code":"ABCD-1234","interval":1,"expires_in":900}' ;;
    https://github.com/login/oauth/access_token) echo '{"access_token":"test-access","token_type":"bearer"}' ;;
    https://api.github.com/user) echo '{"login":"Anna","id":20,"extra":false}' ;;
    https://registry.invalid/*)
        args=()
        for arg in "$@"; do
            case "$arg" in
                =https) args+=(=http) ;;
                https://registry.invalid/*) args+=("http://127.0.0.1:8080/${arg#https://registry.invalid/}") ;;
                *) args+=("$arg") ;;
            esac
        done
        exec /usr/bin/curl "${args[@]}" ;;
    *) exit 1 ;;
esac
SH
printf '#!/bin/sh\ntest "$1" = https://github.com/login/device\n' > bin/open
chmod +x bin/open bin/curl
export PATH="$work/bin:$PATH"
printf '[package]\nname="geo"\nversion="1.0.0"\n' > geo/hilen.toml
echo answer > geo/export.hl
echo 'answer -> I64 = 42' > geo/geo.hl
printf '[package]\nname="app"\n' > app/hilen.toml
echo 'main { print(geo.answer()) }' > app/main.hl
"$server" &
pid=$!
sleep 1
kill -0 "$pid"
"$hl" login
if "$hl" publish --official geo; then exit 1; fi
"$hl" publish geo
if "$hl" publish geo; then exit 1; fi
test "$("$hl" search geo)" = 'anna/geo 1.0.0'
test "$("$hl" info anna/geo)" = 'anna/geo 1.0.0'
curl -fsS "$HILEN_REGISTRY/anna/geo/1.0.0/index.sig" > signature
curl -fsS "$HILEN_REGISTRY/anna/geo/1.0.0/index" > index
{ echo anna/geo/1.0.0; cat index; } | ssh-keygen -Y verify -f allowed -I registry -n hilen-index -s signature
cd app
"$hl" add anna/geo
test "$("$hl" run .)" = 42
"$hl" withdraw anna/geo 1.0.0
test -z "$("$hl" search geo)"
export XDG_CACHE_HOME="$work/clean"
test "$("$hl" run .)" = 42
rm hilen.lock
if "$hl" run .; then exit 1; fi
echo 'registry round trip passed'
cd "$work"
mkdir native
mkfile -n 81000000 native/LICENSE.txt
sed -i "" s/1.0.0/1.1.0/ geo/hilen.toml
"$hl" publish geo native
test "$("$hl" info anna/geo)" = "anna/geo 1.1.0"
echo "multi-request upload passed"
cd "$work"
mkdir sizes
cd sizes
header=$(find "$HOME/.hilen" -name 'session-*' ! -name '*.origin' -type f | head -1)
printf 'answer\n' > export.hl
printf '[package]\nname="size"\nversion="1.0.0"\n' > hilen.toml
touch macos-arm64.hllib
make_index() {
    shasum -a 256 hilen.toml export.hl macos-arm64.hllib | sed 's/  / /' > index
}
send_release() {
    curl -sS -H "@$header" -H 'Expect:' -F index=@index -F hilen.toml=@hilen.toml -F export.hl=@export.hl -F macos-arm64.hllib=@macos-arm64.hllib -o response -w '%{http_code}' "$HILEN_REGISTRY/v1/publish"
}
make_index
overhead=$(cat index export.hl hilen.toml | wc -c)
mkfile -n "$((100000001 - overhead))" macos-arm64.hllib
make_index
test "$(send_release)" = 400
mkfile -n "$((100000000 - overhead))" macos-arm64.hllib
make_index
test "$(send_release)" = 200
test "$(cat response)" = anna/size/1.0.0
echo '100000000 bytes accepted and 100000001 bytes rejected'
