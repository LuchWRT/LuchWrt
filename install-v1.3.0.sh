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
    17.01.7:x86_64) digest='c7b97d11511ca4e064884b03495c396f8df7855bbc143046c14c9ad6c913e49c' ;;
    18.06.9:x86_64) digest='822e5a319b519d459ae857916478cff83e39c9c14c54cf224f158e9d6a93ff89' ;;
    19.07.10:x86_64) digest='95de25bd6b81790648b670f698eccfb11d34c98b694efc309f6a203df4c2c5c9' ;;
    21.02.7:x86_64) digest='5514391a2901bd40cce1030dc797d12aa07abd0832f22b98b74de1408ae09de9' ;;
    22.03.7:aarch64_cortex-a53) digest='9ddadc08bb72f86a4f3a9d3fe8705e54863db637d921dd4e524d6ae708a7a6c6' ;;
    22.03.7:x86_64) digest='494bfb30bc1012ac705ec4a066ab67fe6af8a2d64cbf1d8dce575a1d22b2caf2' ;;
    23.05.6:aarch64_generic) digest='7d1a07a994989a534fb48f15af4728ed285df5383d2ea0802eeb70744288ab59' ;;
    23.05.6:arm_cortex-a15_neon-vfpv4) digest='040804fd54721c2919f5a7e343c3263e57e701e2d00e29ce5ca58bb599112e04' ;;
    23.05.6:x86_64) digest='4cace282470c4091ba3d260a09a650dc2a08a478be9132832b14b4657b2205f9' ;;
    24.10.8:aarch64_generic) digest='1627ba7bc0fe2dd79370e1c95e8038f683949853b0c8d399e0f5c7bda90d99f9' ;;
    24.10.8:arm_cortex-a15_neon-vfpv4) digest='bc1ff6ef3aa95efd02eb019e6ee40c2129f157a02ded30987bf25db6676f0376' ;;
    24.10.8:i386_pentium4) digest='1247debba657f80d986f7de22fecb2e1876c3f54ab838bb5897cc813da35bfed' ;;
    24.10.8:x86_64) digest='5547101bb2ad717d7b1e1b29514bd2e20b12bfcd7b5034750296a32dff41fb90' ;;
    25.12.4:aarch64_generic) digest='8ef8c39dedbb905babe4e50202ed2b0a8230fe3c0c317578dcb5d9c380c5c912' ;;
    25.12.5:aarch64_generic) digest='17335ce43243b63ff57f4b5c2a126807cd2c6a4333838efbd3d45bb80338cbf1' ;;
    25.12.5:arm_cortex-a15_neon-vfpv4) digest='077c8363cc75ef1c3438033ba3775f1121ab65c93c791379b8a74e877de9673d' ;;
    25.12.5:i386_pentium4) digest='47215e1d6ea98a1299b8fbf78a0b117ae880d4007df8f9592b981ddbd527438e' ;;
    25.12.5:x86_64) digest='7a448cfcf75ea1b596e487bee21ec0f3caf1f4871f004966c8ffc50e10c6b750' ;;
    25.12.6:aarch64_generic) digest='01c4259adcd672f9f231f636122cb1d00dffb3d685bb11d221149c6903714938' ;;
    25.12.6:x86_64) digest='81c62d37b061d5c1a9801114f7ac2dfcb3e87f064a5cffcaacbb06e7677d8f7b' ;;
    *)
        case "$(uname -m):$arch" in
        i?86:i386*|i?86:386|i?86:x86|x86_64:i386*|x86_64:386|x86_64:x86) digest='baffcbe22ef4dcb11b81a40aff100ee074396aac813a0a45d973e55a1e3f47ce' ;;
        x86_64:x86_64|x86_64:amd64) digest='7d060d67943ba21ce696e00b4b042907f8c8405a05772cd095dd01071146f0d5' ;;
        aarch64:aarch64_*|aarch64:aarch64|aarch64:arm64) digest='5414d4d9ab2e260fd0ef681e1e8a23aec3c5c7fd9299ee90d53d90dac7455cf9' ;;
        armv[5-8]*:arm_arm926*|armv[5-8]*:arm_xscale*|armv[5-8]*:arm_fa526*|armv[5-8]*:armv5) digest='0fc89b7d70c82ae10360929e0e5c182d6a7ea069aeeeb817fb0f2114b4d7e61c' ;;
        armv[678]*:arm_arm1176*|armv[678]*:arm_mpcore*|armv[678]*:armv6) digest='07375282d993edd80304ec9b490da76cfa2b53276b36c723abe0380fc6f77712' ;;
        armv[78]*:arm_cortex-a*|armv[78]*:armv7) digest='685dfbf4f133bf74a22735ff5a178c39880cabe5a63c68bf6e6333a469126043' ;;
        mips*:mips_*|mips*:mips) digest='9fdacd2f43cf7bb83be0069eabc2a17138a619f8934d2099de7d7b3d16f3e753' ;;
        mips*:mipsel_*|mips*:mipsle) digest='dde03280c5218fe334758586bdef3bc3d7fb4db603e7d7a84c19c568683ca5d8' ;;
        *) fail 'для процессора этого роутера пока нет подписанной сборки Luch' ;;
        esac ;;
esac
tmp=$(mktemp /tmp/luch-bootstrap.XXXXXX) || fail 'не удалось создать временный файл'
trap 'exit 1' 1 2 3 15
retry() { attempts=$1; shift; delay=2; while ! "$@"; do attempts=$((attempts - 1)); [ "$attempts" -gt 0 ] || return 1; sleep "$delay"; delay=$((delay * 2)); done; }
url='https://github.com/LuchWRT/LuchWrt/releases/download/v1.3.0/bootstrap-'$digest'.sh'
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
