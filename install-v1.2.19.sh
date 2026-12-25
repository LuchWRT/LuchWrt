#!/bin/sh
set -eu
umask 077
fail() { printf 'Luch VPN: %s\n' "$1" >&2; if [ -n "${log:-}" ]; then printf 'Ошибка: %s\n' "$1" >> "$log"; fi; exit 1; }
[ "$(id -u)" = 0 ] || fail 'установку нужно запускать от имени root'
[ -r /etc/openwrt_release ] || fail 'не удалось определить OpenWrt'
log=$(mktemp /tmp/luch-install.XXXXXX) || fail 'не удалось создать журнал установки'
tmp=''
cleanup() { [ -z "$tmp" ] || rm -f "$tmp"; }
trap 'status=$?; cleanup; if [ -n "$log" ]; then if [ "$status" -ne 0 ]; then printf "Luch VPN: подробности ошибки: %s\n" "$log" >&2; else rm -f "$log"; fi; fi; exit "$status"' 0
release=''
arch=''
while IFS='=' read -r field value; do
    case "$field" in DISTRIB_RELEASE) release=$value ;; DISTRIB_ARCH) arch=$value ;; esac
done < /etc/openwrt_release
release=${release#\'}; release=${release%\'}; release=${release#\"}; release=${release%\"}
arch=${arch#\'}; arch=${arch%\'}; arch=${arch#\"}; arch=${arch%\"}
[ -n "$release" ] || fail 'не удалось определить версию OpenWrt'
# Read the package ABI when old OpenWrt images omit DISTRIB_ARCH. Never
# derive package names from uname alone: endian and ARM ABI must agree.
if [ -z "$arch" ]; then
    if command -v apk >/dev/null 2>&1; then
        arch=$(apk --print-arch 2>> "${log:-/dev/null}") || fail 'не удалось узнать архитектуру пакетов через apk'
    elif command -v opkg >/dev/null 2>&1; then
        arch_output=$(opkg print-architecture 2>> "${log:-/dev/null}") || fail 'не удалось узнать архитектуру пакетов через opkg'
        arch=$(printf '%s\n' "$arch_output" | awk '
            BEGIN { priority=-2147483649 }
            NF == 0 { next }
            NF != 3 || $1 != "arch" || $3 !~ /^-?[0-9]+$/ || $3+0 < -2147483648 || $3+0 > 2147483647 { invalid=1; next }
            $2 == "all" || $2 == "noarch" { next }
            $2 !~ /^[A-Za-z0-9][A-Za-z0-9._+-]*$/ || length($2) > 64 { invalid=1; next }
            $3+0 > priority { priority=$3+0; selected=$2; ambiguous=0; next }
            $3+0 == priority && selected != $2 { ambiguous=1 }
            END { if (invalid || ambiguous || selected == "") exit 1; print selected }
        ') || fail 'opkg сообщил неоднозначную или некорректную архитектуру пакетов'
    else
        fail 'не удалось определить архитектуру пакетов: нужны opkg или apk'
    fi
fi
[ "${#arch}" -le 64 ] || fail 'слишком длинная архитектура пакетов OpenWrt'
case "$arch" in
    ''|all|noarch|*[!A-Za-z0-9._+-]*) fail 'некорректная архитектура пакетов OpenWrt' ;;
esac
case "$(uname -m):$arch" in
    x86_64:x86_64|x86_64:amd64|i?86:i386*|i?86:386|i?86:x86|x86_64:i386*|x86_64:386|x86_64:x86) ;;
    aarch64:aarch64|aarch64:aarch64_*|aarch64:arm64) ;;
    armv[78]*:arm_cortex-a*|armv[78]*:armv7|armv[678]*:arm_arm1176*|armv[678]*:arm_mpcore*|armv[678]*:armv6|armv[5-8]*:arm_arm926*|armv[5-8]*:arm_xscale*|armv[5-8]*:arm_fa526*|armv[5-8]*:armv5) ;;
    mips*:mips_*|mips*:mipsel_*|mips*:mips|mips*:mipsle) ;;
    *) fail 'архитектура пакетов не соответствует процессору или для неё нет сборки Luch' ;;
esac

case "$release:$arch" in
    17.01.7:x86_64) digest='56fb1c5bb4c42586c0e289e8917757ead3b35bbd61b15fc53182f545dd1e914d' ;;
    18.06.9:x86_64) digest='602d8c429b84a2f8a0ab7c837f82ab89379e23072286358bbf558181ab3bf107' ;;
    19.07.10:x86_64) digest='bec0902f37f3fc06a5f4cd8dd6a3958fc1e22853aed70da73afcde2101aab685' ;;
    21.02.7:x86_64) digest='0282cbfb1f89bb84edcccd6d0694922b30838c33997d2ea8e7c5d7888c910b7c' ;;
    22.03.7:aarch64_cortex-a53) digest='8716c0d4fca7f795269324a9bc877aa8395514518a40a59f92d311948efd4333' ;;
    22.03.7:x86_64) digest='13bb4be96ef68c15bfadc19048c3c759891517175b49ca0dbb0c77b764050658' ;;
    23.05.6:aarch64_generic) digest='dabda12127f504bc89e3572965492b7788e08344c51560ccb2cc81ff3e5ff968' ;;
    23.05.6:arm_cortex-a15_neon-vfpv4) digest='7f9e84afc313f4c8638b2413262b57dcc23a1e4a98af9f1c6f3c604e06a5e153' ;;
    23.05.6:x86_64) digest='985faba20c9c369357a8cc472718962d47d8331551d8d1b74a2038a0bb8d5a5b' ;;
    24.10.8:aarch64_generic) digest='4fb72edb42bb00e96f45571347872023dadea6ec3cbabb168c16808432ac5643' ;;
    24.10.8:arm_cortex-a15_neon-vfpv4) digest='402bc02fe3554b72660090a068ba892401cc06205e4372570dac90e984a2d3fb' ;;
    24.10.8:i386_pentium4) digest='569c3a18a7780fe3fa8e266ed58ca9061c8a96276148bdefe4a52a9184da3733' ;;
    24.10.8:x86_64) digest='bdf84a6a813fa8f4e47edc768393894c08739da15d18e85cf927bf8fc8daeab2' ;;
    25.12.4:aarch64_generic) digest='5afe4878900fd7320530a0728a985069d45f9d2311615838489db9524cdb1108' ;;
    25.12.5:aarch64_generic) digest='e2230dc709b7dbd5029c04939b1d3844ff6c4ace4424ccd7f0be873284c1c2db' ;;
    25.12.5:arm_cortex-a15_neon-vfpv4) digest='8e6638842a7c07e58649eabbfb5249468e59d4e0ab8fc484cd3e99fa596959ae' ;;
    25.12.5:i386_pentium4) digest='d1366aee089656b063ecd9d81219b34f9b0182a76828cde8462d0fd6c2a524e6' ;;
    25.12.5:x86_64) digest='abffb90f6d64e087816706f5ddb4f6a391a729f020877006339149cb32a0afef' ;;
    25.12.6:aarch64_generic) digest='5b2826fbf563970ea0078f29b90b366994e673cb99fd19d0b981122098707088' ;;
    25.12.6:x86_64) digest='2938396cb3fe1b827ad3313ebfca2ba509769147c5b0908300695352968b14e7' ;;
    *)
        case "$(uname -m):$arch" in
        i?86:i386*|i?86:386|i?86:x86|x86_64:i386*|x86_64:386|x86_64:x86) digest='05d32169ce8094d3250ce158bea1b0b9e16b96d8ae98fed17a2d8d814b58fb61' ;;
        x86_64:x86_64|x86_64:amd64) digest='4fd17c0d32e70b94d8dc4f1444cf8696e77a5a3b6ddfcfa733fefa2b04b18341' ;;
        aarch64:aarch64_*|aarch64:aarch64|aarch64:arm64) digest='1c77b06913533527ec09595ef86b1a979f6b4300a2efcd0141a28f0c5d324986' ;;
        armv[5-8]*:arm_arm926*|armv[5-8]*:arm_xscale*|armv[5-8]*:arm_fa526*|armv[5-8]*:armv5) digest='ef2017f86f33c490644978bf13c13a2048ac89f68de69c3560c5ac0ef239c2cb' ;;
        armv[678]*:arm_arm1176*|armv[678]*:arm_mpcore*|armv[678]*:armv6) digest='2782c44cfc76d74b7fc92362ab023fe5e0c93235309e5d1cd05d232e0c6fb968' ;;
        armv[78]*:arm_cortex-a*|armv[78]*:armv7) digest='84808d562ca4fb35692a43fc72adfc78318fa6377fe15ec3debf32053572be02' ;;
        mips*:mips_*|mips*:mips) digest='da551850c8cc382058549c921fea503fe97a93850d68d102b0fbb8551c876c90' ;;
        mips*:mipsel_*|mips*:mipsle) digest='72e8c3c6da57e9f2161bc7e82aeacbf9c3d0ea930f1bdada1af14c61361f6e50' ;;
        *) fail 'для процессора этого роутера пока нет подписанной сборки Luch' ;;
        esac ;;
esac
tmp=$(mktemp /tmp/luch-bootstrap.XXXXXX) || fail 'не удалось создать временный файл'
trap 'exit 1' 1 2 3 15
retry() { attempts=$1; shift; delay=2; while ! "$@"; do attempts=$((attempts - 1)); [ "$attempts" -gt 0 ] || return 1; sleep "$delay"; delay=$((delay * 2)); done; }
url='https://github.com/LuchWRT/LuchWrt/releases/download/v1.2.19/bootstrap-'$digest'.sh'
# Download through verified HTTPS. Old OpenWrt wget may have no SSL support;
# install HTTPS support through the existing system feeds and signature policy.
# No feed URLs, trust keys or signature settings are changed here.
ensure_checksum() {
    if command -v sha256sum >/dev/null 2>&1 && sha256sum /dev/null >> "$log" 2>&1; then
        return 0
    fi
    if command -v busybox >/dev/null 2>&1 && busybox sha256sum /dev/null >> "$log" 2>&1; then
        sha256sum() { busybox sha256sum "$@"; }
        return 0
    fi
    printf 'Luch VPN: устанавливаю SHA256 из системных пакетов...\n'
    if command -v apk >/dev/null 2>&1; then
        retry 3 apk update >> "$log" 2>&1 || printf 'Luch VPN: каталог пакетов обновлён не полностью; пробую доступные пакеты.\n'
        retry 3 apk add coreutils-sha256sum >> "$log" 2>&1 || return 1
    elif command -v opkg >/dev/null 2>&1; then
        retry 3 opkg update >> "$log" 2>&1 || printf 'Luch VPN: каталог пакетов обновлён не полностью; пробую доступные пакеты.\n'
        retry 3 opkg install coreutils-sha256sum >> "$log" 2>&1 || return 1
    else
        printf 'не найден системный менеджер пакетов для установки SHA256\n' >> "$log"
        return 1
    fi
    if command -v sha256sum >/dev/null 2>&1 && sha256sum /dev/null >> "$log" 2>&1; then
        return 0
    fi
    printf 'после установки coreutils-sha256sum команда SHA256 недоступна или не работает\n' >> "$log"
    return 1
}
download_with_limit() {
    if [ "$download_limit" -gt 0 ]; then
        (ulimit -f "$download_limit"; "$@")
    else
        "$@"
    fi
}
download_https() {
    download_file=$1
    download_url=$2
    download_limit=${3:-0}
    case "$download_limit" in ''|*[!0-9]*) return 1 ;; esac
    if command -v curl >/dev/null 2>&1; then
        download_with_limit retry 3 curl --fail --location --max-time 60 --output "$download_file" "$download_url" >> "$log" 2>&1 && return 0
    elif command -v wget >/dev/null 2>&1; then
        download_with_limit retry 3 wget -T 60 -q -O "$download_file" "$download_url" >> "$log" 2>&1 && return 0
    fi
    printf 'Luch VPN: устанавливаю поддержку HTTPS из системных пакетов...\n'
    if command -v apk >/dev/null 2>&1; then
        retry 3 apk update >> "$log" 2>&1 || printf 'Luch VPN: каталог пакетов обновлён не полностью; пробую доступные пакеты.\n'
        retry 3 apk add curl ca-certificates ca-bundle >> "$log" 2>&1 || return 1
    elif command -v opkg >/dev/null 2>&1; then
        retry 3 opkg update >> "$log" 2>&1 || printf 'Luch VPN: каталог пакетов обновлён не полностью; пробую доступные пакеты.\n'
        retry 3 opkg install curl ca-certificates ca-bundle >> "$log" 2>&1 || return 1
    else
        return 1
    fi
    command -v curl >/dev/null 2>&1 || return 1
    download_with_limit retry 3 curl --fail --location --max-time 60 --output "$download_file" "$download_url" >> "$log" 2>&1
}

download_https "$tmp" "$url" 256 || fail 'не удалось загрузить установщик по HTTPS'
ensure_checksum || fail 'не удалось установить средство проверки SHA-256'
actual=$(sha256sum "$tmp") || fail 'не удалось проверить установщик'
actual=${actual%% *}
[ "$actual" = "$digest" ] || fail 'установщик не прошёл проверку целостности'
rm -f "$log"
log=''
sh "$tmp"
