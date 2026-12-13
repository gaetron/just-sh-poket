#!/usr/bin/env bash
# just.sh (Ubuntu) - solo interfaccia

#region config
SCRIPT_FILE="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(dirname "$SCRIPT_FILE")"
CONFIG_FILE="$SCRIPT_DIR/config.txt"
REPO_RAW="https://raw.githubusercontent.com/gaetron/just-sh-poket/ubuntu"
REMOTE_NAME="just.sh"
export PATH="$HOME/.local/bin:$PATH"

MUSIC_DIR="$(xdg-user-dir MUSIC 2>/dev/null)"
if [ -z "$MUSIC_DIR" ] || [ "$MUSIC_DIR" = "$HOME" ]; then
    MUSIC_DIR="$HOME/Music"
fi
#endregion

#region helpers
if ! command -v apt-get >/dev/null 2>&1; then
    echo "Questo script serve Ubuntu/Debian (apt non trovato)."
    exit 1
fi

if [ "$(id -u)" -eq 0 ]; then
    SUDO=""
elif command -v sudo >/dev/null 2>&1; then
    SUDO="sudo"
else
    echo "Serve sudo (oppure esegui lo script come root)."
    exit 1
fi

net_ok() {
    curl -s --max-time 3 -o /dev/null https://pypi.org
}

apt_installed() {
    dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q "install ok installed"
}

apt_refresh() {
    [ -n "$APT_REFRESHED" ] && return 0
    echo "Aggiorno elenco pacchetti apt..."
    $SUDO apt-get update -qq >/dev/null 2>&1
    APT_REFRESHED=1
}

lib_track() {
    grep -qxF "lib|$1|$2" "$CONFIG_FILE" 2>/dev/null || echo "lib|$1|$2" >> "$CONFIG_FILE"
}

lib_untrack() {
    [ -f "$CONFIG_FILE" ] || return 0
    grep -vxF "lib|$1|$2" "$CONFIG_FILE" > "$CONFIG_FILE.tmp"
    mv "$CONFIG_FILE.tmp" "$CONFIG_FILE"
}

# installa solo i pacchetti mancanti e li registra come installati da just.sh
apt_ensure() {
    local p missing=()
    for p in "$@"; do
        apt_installed "$p" || missing+=("$p")
    done
    [ ${#missing[@]} -eq 0 ] && return 0

    echo "Installo: ${missing[*]}..."
    apt_refresh
    $SUDO apt-get install -y "${missing[@]}"

    for p in "${missing[@]}"; do
        apt_installed "$p" && lib_track apt "$p"
    done
    for p in "$@"; do
        apt_installed "$p" || return 1
    done
    return 0
}

# installa se manca e aggiorna se c'è una versione nuova (una riga per pacchetto)
apt_check() {
    local fresh=0
    apt_refresh
    echo "Controllo aggiornamenti $1..."
    apt_installed "$1" || fresh=1
    $SUDO apt-get install -y "$1" >/dev/null 2>&1
    if [ "$fresh" -eq 1 ] && apt_installed "$1"; then
        lib_track apt "$1"
    fi
}

pip_install() {
    python3 -m pip install --user $PIP_BREAK --disable-pip-version-check "$@"
}
#endregion

#region boot
if ! command -v curl >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1 || ! python3 -m pip --version >/dev/null 2>&1; then
    echo "Installo dipendenze mancanti (curl, python3, pip)..."
    apt_ensure curl python3 python3-pip
fi

# Ubuntu recenti bloccano pip di sistema (PEP 668): serve il flag solo se presente il marcatore
PIP_BREAK=""
STDLIB="$(python3 -c 'import sysconfig; print(sysconfig.get_path("stdlib"))' 2>/dev/null)"
if [ -n "$STDLIB" ] && [ -f "$STDLIB/EXTERNALLY-MANAGED" ]; then
    PIP_BREAK="--break-system-packages"
fi
#endregion

#region utility1 - yt-dlp
utility1() {
    clear

    if net_ok; then
        echo "Controllo aggiornamenti yt-dlp..."
        pip_install --upgrade yt-dlp yt-dlp-ejs >/dev/null 2>&1

        apt_check ffmpeg
        apt_check nodejs
    else
        echo "Nessuna connessione, salto controllo aggiornamenti."
    fi

    if ! command -v yt-dlp >/dev/null 2>&1; then
        echo "yt-dlp non installato e nessuna connessione disponibile."
        read -p "Premi INVIO per continuare..." _
        return 1
    fi

    if ! command -v ffmpeg >/dev/null 2>&1; then
        echo "ffmpeg non installato e nessuna connessione disponibile: le conversioni audio/video non funzioneranno."
    fi

    EXTRA=(--js-runtimes node)
    [ -f "$SCRIPT_DIR/cookies.txt" ] && EXTRA+=(--cookies "$SCRIPT_DIR/cookies.txt")

    echo ""
    echo "cartella di download:"
    echo "vuoto=default ($HOME/Downloads)"
    echo "music=musica ($HOME/Music)"
    read -p ": " destdir
    case "${destdir,,}" in
        "")    destdir="$HOME/Downloads" ;;
        music) destdir="$HOME/Music" ;;
    esac
    mkdir -p "$destdir"

    read -p "Formato (mp3, mp4, ecc): " formato

    link="$1"
    if [ -z "$link" ]; then
        fav_show 1
        while true; do
            read -p "Link video: " link
            if resolved="$(fav_resolve 1 "$link")"; then
                link="$resolved"
                break
            fi
            echo "Preferito non trovato."
        done
    fi

    if [ "$formato" = "mp3" ]; then
        yt-dlp "${EXTRA[@]}" -x --audio-format mp3 -o "$destdir/%(title)s.%(ext)s" "$link"
    else
        yt-dlp "${EXTRA[@]}" --recode-video "$formato" -o "$destdir/%(title)s.%(ext)s" "$link"
    fi

    read -p "Premi INVIO per continuare..." _
}
#endregion

#region utility2 - neofetch+
utility2() {
    clear

    if net_ok; then
        if ! command -v neofetch >/dev/null 2>&1 && ! command -v fastfetch >/dev/null 2>&1; then
            apt_ensure neofetch || apt_ensure fastfetch
        fi
    fi

    if command -v neofetch >/dev/null 2>&1; then
        neofetch
    elif command -v fastfetch >/dev/null 2>&1; then
        fastfetch
    else
        uname -a
    fi

    echo ""
    echo "== Batteria =="
    BAT=""
    for b in /sys/class/power_supply/BAT*; do
        [ -d "$b" ] && BAT="$b" && break
    done

    if [ -n "$BAT" ]; then
        PERC=$(cat "$BAT/capacity" 2>/dev/null)
        STATO=$(cat "$BAT/status" 2>/dev/null)
        echo "Livello: ${PERC}%"
        echo "Stato: $STATO"

        CAP_DESIGN=""; CAP_NOW=""; UNIT=""
        if [ -r "$BAT/energy_full_design" ] && [ -r "$BAT/energy_full" ]; then
            CAP_DESIGN=$(cat "$BAT/energy_full_design" 2>/dev/null)
            CAP_NOW=$(cat "$BAT/energy_full" 2>/dev/null)
            UNIT="mWh"
        elif [ -r "$BAT/charge_full_design" ] && [ -r "$BAT/charge_full" ]; then
            CAP_DESIGN=$(cat "$BAT/charge_full_design" 2>/dev/null)
            CAP_NOW=$(cat "$BAT/charge_full" 2>/dev/null)
            UNIT="mAh"
        fi

        if [ -n "$CAP_DESIGN" ] && [ -n "$CAP_NOW" ] && [ "$CAP_DESIGN" -gt 0 ] 2>/dev/null; then
            echo "Capacità di fabbrica: $((CAP_DESIGN / 1000)) $UNIT"
            echo "Capacità attuale: $((CAP_NOW / 1000)) $UNIT"
            echo "Salute: $((CAP_NOW * 100 / CAP_DESIGN))%"
        else
            echo "Capacità di fabbrica/attuale: non disponibile su questo dispositivo."
        fi
    else
        echo "Nessuna batteria rilevata (PC fisso o server)."
    fi

    echo ""
    echo "== Archiviazione =="
    df -h / 2>/dev/null | awk 'NR==2 {print "Totale: "$2"\nUsato: "$3"\nLibero: "$4}'

    echo ""
    echo "== Rete =="
    ROUTE=$(ip route get 1.1.1.1 2>/dev/null)
    IP_ADDR=$(echo "$ROUTE" | awk '{for(i=1;i<NF;i++) if($i=="src") {print $(i+1); exit}}')
    IFACE=$(echo "$ROUTE" | awk '{for(i=1;i<NF;i++) if($i=="dev") {print $(i+1); exit}}')
    if [ -n "$IP_ADDR" ]; then
        echo "IP locale: $IP_ADDR ($IFACE)"
        if ip addr show "$IFACE" 2>/dev/null | grep -q "dynamic"; then
            echo "Assegnazione: dinamica (DHCP)"
        else
            echo "Assegnazione: statica"
        fi
    else
        echo "Nessuna connessione di rete attiva."
    fi

    read -p "Premi INVIO per continuare..." _
}
#endregion

#region utility3 - scanner rete
utility3() {
    clear

    if net_ok; then
        apt_check nmap
        apt_check dnsutils
        apt_check iw
    else
        echo "Nessuna connessione internet, salto controllo aggiornamenti."
    fi

    if ! command -v nmap >/dev/null 2>&1; then
        echo "nmap non installato e nessuna connessione disponibile."
        read -p "Premi INVIO per continuare..." _
        return 1
    fi

    NETS=$(ip -o -4 addr show scope global 2>/dev/null | awk '
        {
            iface=$2; split($4,a,"/"); ip=a[1]; bits=a[2]+0
            if (iface ~ /^(lo|docker|veth|br-|virbr|lxcbr|lxdbr|tun|tap|wg|cni|flannel|zt)/) next
            if (ip !~ /^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)/) next
            if (bits<24) bits=24
            printf "%s %s %d\n", iface, ip, bits
        }')

    if [ -z "$NETS" ]; then
        echo "Nessuna rete locale trovata (collegati a un wifi o a un cavo)."
        read -p "Premi INVIO per continuare..." _
        return 1
    fi

    PRIM=$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<NF;i++) if($i=="dev") {print $(i+1); exit}}')

    echo ""
    echo "== Carico e velocità connessione =="

    if [ -n "$PRIM" ]; then
        LS=$(cat "/sys/class/net/$PRIM/speed" 2>/dev/null)
        if ! [[ "$LS" =~ ^[0-9]+$ ]] || [ "$LS" -le 0 ]; then
            LS=""
            if command -v iw >/dev/null 2>&1; then
                LS=$(iw dev "$PRIM" link 2>/dev/null | awk '/tx bitrate/ {print $3; exit}')
            fi
        fi
        [ -n "$LS" ] && echo "Velocità link $PRIM: $LS Mbit/s"

        if [ -r "/sys/class/net/$PRIM/statistics/rx_bytes" ]; then
            R1=$(cat "/sys/class/net/$PRIM/statistics/rx_bytes")
            T1=$(cat "/sys/class/net/$PRIM/statistics/tx_bytes")
            sleep 2
            R2=$(cat "/sys/class/net/$PRIM/statistics/rx_bytes")
            T2=$(cat "/sys/class/net/$PRIM/statistics/tx_bytes")
            awk -v a=$((R2-R1)) -v b=$((T2-T1)) 'BEGIN { printf "Carico attuale: Download %.2f Mbit/s | Upload %.2f Mbit/s\n", a*8/2/1000000, b*8/2/1000000 }'
        fi
    fi

    echo "Test download/upload in corso (circa 15 secondi)..."
    DL=$(curl -s -o /dev/null -w '%{speed_download}' --connect-timeout 5 --max-time 8 "https://speed.cloudflare.com/__down?bytes=25000000")
    UL=$(head -c 5000000 /dev/zero | curl -s -o /dev/null -w '%{speed_upload}' --connect-timeout 5 --max-time 8 --data-binary @- "https://speed.cloudflare.com/__up")
    if ! awk -v s="${DL:-0}" 'BEGIN { exit !(s>0) }'; then
        DL=$(curl -s -o /dev/null -w '%{speed_download}' --connect-timeout 5 --max-time 8 "http://speedtest.tele2.net/10MB.zip")
    fi
    if ! awk -v s="${UL:-0}" 'BEGIN { exit !(s>0) }'; then
        UL=$(head -c 5000000 /dev/zero | curl -s -o /dev/null -w '%{speed_upload}' --connect-timeout 5 --max-time 8 --data-binary @- "http://speedtest.tele2.net/upload.php")
    fi
    if awk -v d="${DL:-0}" -v u="${UL:-0}" 'BEGIN { exit !(d>0 || u>0) }'; then
        awk -v d="${DL:-0}" -v u="${UL:-0}" 'BEGIN { printf "Download: %.1f Mbit/s | Upload: %.1f Mbit/s\n", d*8/1000000, u*8/1000000 }'
    else
        echo "Test di velocità non riuscito (server non raggiungibili)."
    fi

    while read -r IFACE MY_IP BITS; do
        echo ""
        echo "== Rete $IFACE: $MY_IP/$BITS =="

        GW=$(ip route show default dev "$IFACE" 2>/dev/null | awk '{print $3; exit}')

        if [ -n "$GW" ] && [ "${GW%.*}" = "${MY_IP%.*}" ]; then
            DNSOPT="--dns-servers $GW"
        else
            DNSOPT="--system-dns"
        fi

        echo "Scansione in corso..."
        RES=$(nmap -sn -T4 $DNSOPT -PS22,80,443,445,8080,62078 "$MY_IP/$BITS" -oG - </dev/null 2>/dev/null | awk '
            /Status: Up/ { n=$3; gsub(/[()]/,"",n); print $2, n }')

        # aggiunge i dispositivi visti nella tabella ARP (anche se non rispondono ai ping)
        NEIGH=$(ip -4 neigh show dev "$IFACE" 2>/dev/null | awk '$1 ~ /^[0-9.]+$/ && $NF!="FAILED" && $NF!="INCOMPLETE" {print $1}')
        RES=$(printf '%s\n%s\n' "$RES" "$NEIGH" | awk 'NF && !seen[$1]++' | sort -t. -k1,1n -k2,2n -k3,3n -k4,4n)

        echo ""
        printf "%-16s %s\n" "IP" "NOME / TIPO"
        echo "--------------------------------------------"

        COUNT=0
        while read -r IP NAME; do
            [ -z "$IP" ] && continue

            if [ "$IP" = "$MY_IP" ]; then
                NAME="questo PC ($(hostname))"
            else
                if [ -z "$NAME" ] && command -v dig >/dev/null 2>&1; then
                    NAME=$(dig +short +time=1 +tries=1 -p 5353 -x "$IP" @"$IP" 2>/dev/null | grep -v '^;' | head -n1 | sed 's/\.$//')
                fi

                if [ -z "$NAME" ]; then
                    PORTS=$(nmap -Pn -T4 --max-retries 1 --host-timeout 5s --open -p 22,80,443,445,554,631,5555,7000,8008,8009,9100,62078 "$IP" -oG - </dev/null 2>/dev/null | sed -n 's/.*Ports: //p')
                    TITLE=""
                    case "$PORTS" in
                        *80/open*)
                            TITLE=$(curl -s --max-time 2 "http://$IP/" 2>/dev/null | tr '\n' ' ' | sed -n 's/.*<[Tt][Ii][Tt][Ll][Ee][^>]*>\([^<]*\)<.*/\1/p' | sed 's/^ *//;s/ *$//' | head -c 40)
                            ;;
                    esac
                    HINT=""
                    case "$PORTS" in
                        *62078/open*) HINT="iPhone/iPad (Apple)" ;;
                        *8009/open*|*8008/open*) HINT="Chromecast / Android TV" ;;
                        *9100/open*|*631/open*) HINT="Stampante" ;;
                        *554/open*) HINT="Telecamera IP" ;;
                        *7000/open*) HINT="Apple TV / AirPlay" ;;
                        *5555/open*) HINT="Dispositivo Android (adb)" ;;
                        *445/open*) HINT="PC Windows / NAS" ;;
                        *22/open*) HINT="Dispositivo Linux (ssh)" ;;
                        *80/open*|*443/open*) HINT="Dispositivo con pagina web" ;;
                    esac
                    NAME="${TITLE:-$HINT}"
                fi

                if [ -n "$GW" ] && [ "$IP" = "$GW" ]; then
                    NAME="router${NAME:+ - $NAME}"
                fi
            fi

            printf "%-16s %s\n" "$IP" "${NAME:--}"
            COUNT=$((COUNT+1))
        done <<< "$RES"

        echo ""
        echo "Dispositivi trovati: $COUNT"
    done <<< "$NETS"

    echo ""
    read -p "Premi INVIO per continuare..." _
}
#endregion

#region utility4 - library manager
utility4() {
    local -a TYPES NAMES VERS
    local n k last mark cmd action num kind name ver st

    lib_protected() {
        case "$1:$2" in
            apt:curl|apt:python3|apt:python3-pip|pip:pip|pip:setuptools|pip:wheel) return 0 ;;
        esac
        return 1
    }

    while true; do
        clear
        TYPES=(); NAMES=(); VERS=(); n=0

        # apt: solo i pacchetti installati da just.sh (registrati in config.txt)
        while read -r name; do
            [ -z "$name" ] && continue
            st=$(dpkg-query -W -f='${Status}|${Version}' "$name" 2>/dev/null)
            case "$st" in
                "install ok installed|"*) ver="${st#*|}" ;;
                *) continue ;;
            esac
            n=$((n+1)); TYPES[$n]="apt"; NAMES[$n]="$name"; VERS[$n]="$ver"
        done < <(awk -F'|' '$1=="lib" && $2=="apt" {print $3}' "$CONFIG_FILE" 2>/dev/null | sort -u)

        # pip: librerie dell'utente (--user)
        while read -r name ver; do
            [ -z "$name" ] && continue
            n=$((n+1)); TYPES[$n]="pip"; NAMES[$n]="$name"; VERS[$n]="$ver"
        done < <(python3 -m pip list --user --disable-pip-version-check --format=freeze 2>/dev/null | sed 's/==/ /')

        echo "== Librerie installate =="
        last=""
        for ((k=1; k<=n; k++)); do
            if [ "${TYPES[$k]}" != "$last" ]; then
                last="${TYPES[$k]}"
                echo ""
                if [ "$last" = "apt" ]; then
                    echo "-- apt (pacchetti installati da just.sh) --"
                else
                    echo "-- pip (librerie Python utente) --"
                fi
            fi
            mark=""
            lib_protected "${TYPES[$k]}" "${NAMES[$k]}" && mark="  [protetto]"
            printf "%3d  %-26s %s%s\n" "$k" "${NAMES[$k]}" "${VERS[$k]}" "$mark"
        done

        echo ""
        echo "un@ = elimina | up@ = aggiorna | INVIO = esci"
        read -p "> " cmd

        [ -z "$cmd" ] && return 0

        if [[ "$cmd" =~ ^(un|up)([0-9]+)$ ]]; then
            action="${BASH_REMATCH[1]}"
            num=$((10#${BASH_REMATCH[2]}))
            if [ "$num" -ge 1 ] && [ "$num" -le "$n" ]; then
                kind="${TYPES[$num]}"
                name="${NAMES[$num]}"
                echo ""
                if [ "$action" = "un" ]; then
                    if lib_protected "$kind" "$name"; then
                        echo "$name è una libreria di base e non si può eliminare da qui."
                    elif [ "$kind" = "apt" ]; then
                        $SUDO apt-get remove "$name" && lib_untrack apt "$name"
                    else
                        python3 -m pip uninstall $PIP_BREAK "$name"
                    fi
                else
                    if [ "$kind" = "apt" ]; then
                        apt_refresh
                        $SUDO apt-get install -y --only-upgrade "$name"
                    else
                        pip_install --upgrade "$name"
                    fi
                fi
                echo ""
                read -p "Premi INVIO per continuare..." _
            else
                echo "Numero non valido."
                sleep 1
            fi
        else
            echo "Comando non valido."
            sleep 1
        fi
    done
}
#endregion

#region funtions

#region fav-funtion
fav_file() {
    echo "$CONFIG_FILE"
}

fav_add() {
    local util="$1" file link name num
    file="$(fav_file)"

    echo ""
    read -p "Link da salvare per la utility $util: " link
    if [ -z "$link" ]; then
        echo "Nessun link inserito."
        sleep 1
        return 1
    fi
    link="${link//|/%7C}"

    read -p "Nome personalizzato (INVIO = mostra il link): " name
    name="${name//|/ }"

    num=$(awk -F'|' -v u="$util" '$1=="fav" && $2==u && $3+0>m { m=$3+0 } END { print m+1 }' "$file" 2>/dev/null)
    [ -z "$num" ] && num=1

    echo "fav|$util|$num|$name|$link" >> "$file"

    echo ""
    echo "Salvato come xdfav$num (utility $util)."
    read -p "Premi INVIO per continuare..." _
}

fav_show() {
    local file
    file="$(fav_file)"
    [ -f "$file" ] || return 0
    awk -F'|' -v u="$1" '
        $1=="fav" && $2==u {
            if (!n) { print ""; print "Preferiti:" }
            n++
            label = ($4 != "") ? $4 : $5
            printf " xdfav%s = %s\n", $3, label
        }
        END { if (n) print "" }' "$file"
}

fav_resolve() {
    local util="$1" input="$2" file n saved
    if [[ "$input" =~ ^xdfav([0-9]+)$ ]]; then
        n="${BASH_REMATCH[1]}"
        file="$(fav_file)"
        [ -f "$file" ] || return 1
        saved="$(awk -F'|' -v u="$util" -v n="$n" '$1=="fav" && $2==u && $3==n { print $5; exit }' "$file")"
        [ -n "$saved" ] || return 1
        echo "$saved"
        return 0
    fi
    echo "$input"
}

fav_overwrite() {
    local util="$1" file input num link name
    file="$(fav_file)"

    if [ ! -f "$file" ] || ! awk -F'|' -v u="$util" '$1=="fav" && $2==u { found=1 } END { exit !found }' "$file"; then
        echo "Nessun preferito salvato per la utility $util."
        sleep 2
        return 1
    fi

    fav_show "$util"
    read -p "Quale preferito vuoi sovrascrivere? (numero): " input
    num="${input#xdfav}"
    if ! [[ "$num" =~ ^[0-9]+$ ]]; then
        echo "Numero non valido."
        sleep 1
        return 1
    fi
    num=$((10#$num))

    if ! awk -F'|' -v u="$util" -v n="$num" '$1=="fav" && $2==u && $3==n { found=1 } END { exit !found }' "$file"; then
        echo "Il preferito xdfav$num non esiste."
        sleep 1
        return 1
    fi

    read -p "Nuovo link: " link
    if [ -z "$link" ]; then
        echo "Nessun link inserito, nulla è stato modificato."
        sleep 1
        return 1
    fi
    link="${link//|/%7C}"

    read -p "Nome personalizzato (INVIO = mostra il link): " name
    name="${name//|/ }"

    NEWL="$link" NEWN="$name" awk -F'|' -v OFS='|' -v u="$util" -v n="$num" '
        $1=="fav" && $2==u && $3==n { $4=ENVIRON["NEWN"]; $5=ENVIRON["NEWL"] }
        { print }' "$file" > "$file.tmp" && mv "$file.tmp" "$file"

    echo ""
    echo "xdfav$num aggiornato (utility $util)."
    read -p "Premi INVIO per continuare..." _
}

#endregion

#region share-funtion
share_screen() {
    clear
    cat <<'EOF'
/================================================\
\   ##### #   # ##### #######    @@@@@@  @    @  /
/      #  #   # #        #       @       @    @  \
\      #  #   #  ###     #       @@@@@@  @@@@@@  /
/      #  #   #     #    #            @  @    @  \
\  ####   ##### #####    #       @@@@@@  @    @  /
/                                                \
\====================<Ubuntu>====================/
EOF
    echo ""
    echo "shared_link:$SHARED_LINK"
    echo ""
    cat <<'EOF'
 ################################################
 |  1-yt-dlp             ||  2-null             |
 |  3-null               ||  4-null             |
 |  5-null               ||  6-null             |
 |  7-null               ||  8-null             |
 |  9-null               || 10-null             |
 ################################################
EOF
    echo ""
}

share_function1() {
    utility1 "$SHARED_LINK"
}

share_menu() {
    SHARED_LINK="$1"
    while true; do
        share_screen
        read -p "scegli una funzione: " scelta

        if [ "$scelta" = "exit" ]; then
            clear
            exit 0
        fi

        if [[ "$scelta" =~ ^[0-9]+$ ]] && declare -F "share_function$scelta" >/dev/null; then
            "share_function$scelta"
            return 0
        fi
    done
}

# uso da terminale: just.sh --share <link>
if [ "$1" = "--share" ]; then
    share_menu "$2"
fi
#endregion

#endregion

#region menu
while true; do
    clear
    cat <<'EOF'
/================================================\
\   ##### #   # ##### #######    @@@@@@  @    @  /
/      #  #   # #        #       @       @    @  \
\      #  #   #  ###     #       @@@@@@  @@@@@@  /
/      #  #   #     #    #            @  @    @  \
\  ####   ##### #####    #       @@@@@@  @    @  /
/                                                \
\====================<Ubuntu>====================/

 ################################################
 |  1-yt-dlp             ||  2-neofetch+        |
 |  3-netscan            ||  4-library manager  |
 |  5-null               ||  6-null             |
 |  7-null               ||  8-null             |
 |  9-null               || 10-null             |
 ################################################

EOF
    read -p "scegli una funzione: " scelta

    if [ "$scelta" = "exit" ]; then
        clear
        exit 0
    fi

    if [ "$scelta" = "xdedit" ]; then
        ED="${EDITOR:-nano}"
        command -v "$ED" >/dev/null 2>&1 || apt_ensure "$ED"
        "$ED" "$SCRIPT_FILE"
        exec bash "$SCRIPT_FILE"
    fi

    if [ "$scelta" = "xdreload" ]; then
        exec bash "$SCRIPT_FILE"
    fi

    if [ "$scelta" = "xdupate" ] || [ "$scelta" = "xdupdate" ]; then
        echo "Scarico l'ultima versione da GitHub..."
        if curl -fsSL "$REPO_RAW/$REMOTE_NAME" -o "$SCRIPT_FILE.tmp" \
            && head -n1 "$SCRIPT_FILE.tmp" | grep -q '^#!' \
            && bash -n "$SCRIPT_FILE.tmp"; then
            cp "$SCRIPT_FILE" "$SCRIPT_FILE.bak"
            mv "$SCRIPT_FILE.tmp" "$SCRIPT_FILE"
            exec bash "$SCRIPT_FILE"
        else
            rm -f "$SCRIPT_FILE.tmp"
            echo "Aggiornamento non riuscito: controlla la connessione. Script invariato."
            sleep 2
        fi
    fi

    if [ "$scelta" = "xdinfo" ]; then

        URL_INFO="https://docs.google.com/spreadsheets/d/1p2pwSReLNOqWwvcm5b43FTDhTk3uoyYco9qIMYJxy4c/edit?usp=sharing"

        read -p "Vuoi aprire il link direttamente? [y/n]: " info

        if [ "${info,,}" = "y" ]; then
            if command -v xdg-open >/dev/null 2>&1; then
                xdg-open "$URL_INFO" >/dev/null 2>&1 &
            else
                echo "$URL_INFO"
            fi
        else
            echo "$URL_INFO"
            read -p "Premi INVIO per continuare..." _
        fi
    fi

    if [[ "$scelta" =~ ^xdfav(ourite)?([0-9]+)[[:space:]]+[Oo][Vv]$ ]]; then
        fav_overwrite "${BASH_REMATCH[2]}"
    elif [[ "$scelta" =~ ^xdfav(ourite)?([0-9]+)$ ]]; then
        fav_add "${BASH_REMATCH[2]}"
    fi

    if [[ "$scelta" =~ ^[0-9]+$ ]] && declare -F "utility$((10#$scelta))" >/dev/null; then
        "utility$((10#$scelta))"
    fi

done
#endregion
