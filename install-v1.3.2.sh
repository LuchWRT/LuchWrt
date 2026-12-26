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
    17.01.7:x86_64) digest='66afb599970228bb5d868f3861951abf96b0cd212faa216d18050fd102d0c948' ;;
    18.06.9:x86_64) digest='cf50fdee15f49d837529cd99704f0e10f6e8cb44bbe8b71a6a84621cb8b9461f' ;;
    19.07.10:x86_64) digest='7b9f69ac6f9afaa64d19bc1b347fb5ceed526386db2013862b01adda54d3a6ca' ;;
    21.02.7:x86_64) digest='93041db18ad8cc7ebdc1969ec7573074559689436165ead7af765d3003120086' ;;
    22.03.7:aarch64_cortex-a53) digest='ecea27cae92237515bace478e8044d27a0c99f7c181e13dd2a1600549d7ecc4a' ;;
    22.03.7:x86_64) digest='2fe574e08b0ba3e904a2204e4ec49eb347c3720711b5ed91d5348787a96b49ae' ;;
    23.05.6:aarch64_generic) digest='2c3c180bc1b102b49565c7e753f3102bae4663467d7f6dfd2794d1ebd94c5d6c' ;;
    23.05.6:arm_cortex-a15_neon-vfpv4) digest='fbd4ef258fe25194b170afd31035ff9b86fd53a7f86b584d326d973ec4612835' ;;
    23.05.6:x86_64) digest='e37595faced97b238085590f23565ebc706522c8ccaf7e17f39391c324d383e7' ;;
    24.10.8:aarch64_generic) digest='74d792304b05816f9ab37c366d8b682767c50a7d72a8b3a36ffea4537ac7518a' ;;
    24.10.8:arm_cortex-a15_neon-vfpv4) digest='5327bfbcedaa6c7f349a7141f2663af725d4399fbab648ed6f50348830c22526' ;;
    24.10.8:i386_pentium4) digest='d1019975121cb4389a60b4effa0fda89c9bc51afe45cb45267139b90d34f2b35' ;;
    24.10.8:x86_64) digest='9948740938b106450aaf3af15b3c413cc15394337f0c013ca8feccf7b3389f11' ;;
    25.12.4:aarch64_generic) digest='cfaf322c9a3991bedd8ff04f0379d05c5140bf142b9b11c2b207f339dd0fcd1f' ;;
    25.12.5:aarch64_generic) digest='acdeffa16d392b14c83cfc706a98b924c52e0408bdf9f2e3bf6e000c8574f1e6' ;;
    25.12.5:arm_cortex-a15_neon-vfpv4) digest='e2586f0b7f6b9e4b2180701af827cfc9f3ed917ef38998c932bd04a5914e1dd1' ;;
    25.12.5:i386_pentium4) digest='fe6872949bf2bb065d1e7d331c9a5ab13da7f2559cf6afdbf12b088401827054' ;;
    25.12.5:x86_64) digest='cce8d6dd14264d2665789b8b314219b68aea4a93c8c380f0001c7138d232fc5b' ;;
    25.12.6:aarch64_generic) digest='cc1eaa9ef74ad47ed5c2f9c2b540152a95bc03b9db172f5536445750f93e197f' ;;
    25.12.6:x86_64) digest='21a51b78126b9f4613958fb486112c4ac06fd1461e4df50b028a2e2eea50009e' ;;
    *)
        case "$(uname -m):$arch" in
        i?86:i386*|i?86:386|i?86:x86|x86_64:i386*|x86_64:386|x86_64:x86) digest='c100a5c81e6b0e360173047a2f7b79a36d29e5789a1aff28237a6e7ffdb51b4f' ;;
        x86_64:x86_64|x86_64:amd64) digest='234f8e203c393bcc63595274007619850cace6517b20421a1cd96e71ce695b0d' ;;
        aarch64:aarch64_*|aarch64:aarch64|aarch64:arm64) digest='ec0a2396f312ed48dc60996f1cdeabf812b4844413b98ca20f53b0914bf58653' ;;
        armv[5-8]*:arm_arm926*|armv[5-8]*:arm_xscale*|armv[5-8]*:arm_fa526*|armv[5-8]*:armv5) digest='b736153ac067d04e9b01597a603817bdb9cc8afc448224de38ea8f749a4a5925' ;;
        armv[678]*:arm_arm1176*|armv[678]*:arm_mpcore*|armv[678]*:armv6) digest='e19f206b158d4776d045452b18f9969a9364f5ec73acaf9565f03601d8c9e97d' ;;
        armv[78]*:arm_cortex-a*|armv[78]*:armv7) digest='1e76eb43c201aaef7129eec8e2c5f2a2ca153cb0d39b94ea561fd11c12428a92' ;;
        mips*:mips_*|mips*:mips) digest='2d4aeaca9e8d0fd005abfae10c99817bac92bbaae156da3c50b42305c0d65d6b' ;;
        mips*:mipsel_*|mips*:mipsle) digest='f879290192de523cfe304f66ddf917597663bbd33fe28f29bfdd1aaaf8cfc2cd' ;;
        *) fail 'для процессора этого роутера пока нет подписанной сборки Luch' ;;
        esac ;;
esac
tmp=$(mktemp /tmp/luch-bootstrap.XXXXXX) || fail 'не удалось создать временный файл'
trap 'exit 1' 1 2 3 15
retry() { attempts=$1; shift; delay=2; while ! "$@"; do attempts=$((attempts - 1)); [ "$attempts" -gt 0 ] || return 1; sleep "$delay"; delay=$((delay * 2)); done; }
url='https://github.com/LuchWRT/LuchWrt/releases/download/v1.3.2/bootstrap-'$digest'.sh'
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
sh "$tmp" "$@"
