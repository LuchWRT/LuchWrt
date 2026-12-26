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
    17.01.7:x86_64) digest='989ff5151978aa7dcef8403d0d8f34cb4b66a63b98a582067064af6383dd3b29' ;;
    18.06.9:x86_64) digest='854823e38d71bb281a6f87a605b8a70fe4c4500803dfa4c2ef28d0d3a80bd58d' ;;
    19.07.10:x86_64) digest='cbd38bb28885452f13d4e63fdb5509e57efc8a9e2816467406f97da944fc4cd6' ;;
    21.02.7:x86_64) digest='f22f1630d8b7827e5bd880d4c4b39a0c5b6611d303d42f8c311b3938660bfd19' ;;
    22.03.7:aarch64_cortex-a53) digest='4c403ef87870dec0fa8b8aeca7ff20a4f4cdc27c1f3334c01a350dbd8eccd639' ;;
    22.03.7:x86_64) digest='0b070f359f354af7028e0f2e845fc9c6250d01af4188b56fa1e143eea3bf7748' ;;
    23.05.6:aarch64_generic) digest='e01debb1cb7c6744f74e53e438ba3eda1c325fc2444ba4944743948071e5e08c' ;;
    23.05.6:arm_cortex-a15_neon-vfpv4) digest='3235cd6c92666b774c243ab29ffc54e97dbafe9b3c3d74df56230ffad0841c74' ;;
    23.05.6:x86_64) digest='892feebdbea80a6202c27e780981e449b02cc192ab82ca4c0b18bf766bc0fd73' ;;
    24.10.8:aarch64_generic) digest='c19382e105208cc3af73dab1f91c340adae0ee39322dcc01e7f660a09084b405' ;;
    24.10.8:arm_cortex-a15_neon-vfpv4) digest='4179d5e6ea8775884583284396ae704eccf2cef06daef00de5b7708fb512db1f' ;;
    24.10.8:i386_pentium4) digest='88b00731547793c1aebeadcd02f7f9808bd3ede930450b484f74c4948ce21c6f' ;;
    24.10.8:x86_64) digest='9bdcdfecab5a0328b1199309b5de037f07a662c9a4dd122ecfe8b837a901a450' ;;
    25.12.4:aarch64_generic) digest='df1b8f4e36d50bda5b5f7419b7aada494ed692ed784b2bc8ad0a63aa9605b882' ;;
    25.12.5:aarch64_generic) digest='d83166f796956ff3ec4ec1ca4f3a9e17531a7f7cdff59daf61d53bc7233c6559' ;;
    25.12.5:arm_cortex-a15_neon-vfpv4) digest='10f5fdc6d443a7f1f303d0f3300b72439364bab1fcfa5d1538ac67b39e4fe033' ;;
    25.12.5:i386_pentium4) digest='6efdded0ec30844244e794ff88baf66f1d7ba756ba8d062574dfbede0e732610' ;;
    25.12.5:x86_64) digest='8b680e2cd9ca93a214e33ede96d265f977ab074a98027e30457eae0a116382a9' ;;
    25.12.6:aarch64_generic) digest='b1c083f74ec945ccda223c8455001e600cc5d04062215ab546b3abf4e8cf4c3f' ;;
    25.12.6:x86_64) digest='2cc8085d7437a869394611827b43acd19ab4616c669c3a7d1bf9f1ab904318ad' ;;
    *)
        case "$(uname -m):$arch" in
        i?86:i386*|i?86:386|i?86:x86|x86_64:i386*|x86_64:386|x86_64:x86) digest='b63af6fe8b242e1aaacfbbada4551acb4ba5de283e3de098cd7d16401f8cbe86' ;;
        x86_64:x86_64|x86_64:amd64) digest='171d69e2caca12a98d6138c91d707ec78fdc52d1095052ca9a0b7139b123cb67' ;;
        aarch64:aarch64_*|aarch64:aarch64|aarch64:arm64) digest='85da0763ad9037b782b2ba7505a979bff105854811ab765ace18624874fd5fc1' ;;
        armv[5-8]*:arm_arm926*|armv[5-8]*:arm_xscale*|armv[5-8]*:arm_fa526*|armv[5-8]*:armv5) digest='8bd992a7d948df95323728a04df57550f8dd32404a4d1c8e3d24ee388a51ac78' ;;
        armv[678]*:arm_arm1176*|armv[678]*:arm_mpcore*|armv[678]*:armv6) digest='949bddb8312c907b3da813d27de8374965b53c1ff1611801e0341999645d1b5a' ;;
        armv[78]*:arm_cortex-a*|armv[78]*:armv7) digest='02a3994b5e225e016d832ca0fb0871d55ec8a7ce0142ad54dac61c6780496315' ;;
        mips*:mips_*|mips*:mips) digest='2ecd4d469f4e65b02629de0fcbde23d543775c866c236e3dec0ec2fc2621908c' ;;
        mips*:mipsel_*|mips*:mipsle) digest='862a49c9a6c94c50eaa491603316c8452d1e0bc510322c64d0a312a226344ce9' ;;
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
