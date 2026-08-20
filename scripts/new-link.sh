#!/usr/bin/env bash
set -euo pipefail

# --------------------------------------------------
# Adds a timestamped URL to the lol CSV
# Usage: ./scripts/new-link.sh [url] [title]
# --------------------------------------------------
SCRIPTS_DIR="$(dirname "$(realpath "${BASH_SOURCE[0]}")")"
ROOT_DIR="$(realpath "$SCRIPTS_DIR/..")"
LOL_FILE="$ROOT_DIR/content/lol.csv"
TITLE_BYTES=65536
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

csv_escape() {
    local value="$1"
    value="${value//$'\r'/ }"
    value="${value//$'\n'/ }"
    value="${value//\"/\"\"}"
    printf '"%s"' "$value"
}

# Names the document's charset: the Content-Type header wins, then the
# document's own meta declaration, then empty for the caller to decide.
charset_of() {
    local content_type="$1"
    local body="$2"
    local charset=""
    charset="$(
        printf '%s' "$content_type" |
            sed -n 's/.*charset[[:space:]]*=[[:space:]]*"\?\([^";[:space:]]*\).*/\1/Ip'
    )"
    if [ -z "$charset" ]; then
        charset="$(
            head -c 4096 "$body" | LC_ALL=C perl -0777 -ne '
                print $1 if m{<meta[^>]*charset\s*=\s*["\x27]?([A-Za-z0-9_.:-]+)}i;
            '
        )"
    fi
    charset="$(printf '%s' "$charset" | tr '[:upper:]' '[:lower:]')"
    case "$charset" in
        # legacy latin-1 pages are windows-1252 in practice (WHATWG)
        iso-8859-1 | latin1 | us-ascii | ascii) charset="windows-1252" ;;
    esac
    printf '%s' "$charset"
}

fetch_title() {
    local url="$1"
    local body="$TMP_DIR/body"
    local headers="$TMP_DIR/headers"
    local content_type="" charset="" raw="" title=""

    : >"$body"
    : >"$headers"
    if command -v curl >/dev/null 2>&1; then
        curl \
            --location \
            --silent \
            --show-error \
            --fail \
            --compressed \
            --connect-timeout 5 \
            --max-time 10 \
            --range "0-$((TITLE_BYTES - 1))" \
            --user-agent "arpadvoros.website title fetcher" \
            --dump-header "$headers" \
            "$url" 2>/dev/null | head -c "$TITLE_BYTES" >"$body" || true
    elif command -v wget >/dev/null 2>&1; then
        wget \
            -S -O- \
            --timeout=10 \
            --tries=1 \
            --header="Range: bytes=0-$((TITLE_BYTES - 1))" \
            --user-agent="arpadvoros.website title fetcher" \
            "$url" 2>"$headers" | head -c "$TITLE_BYTES" >"$body" || true
    fi
    content_type="$(grep -i '^[[:space:]]*content-type:' "$headers" | tail -n 1 || true)"
    charset="$(charset_of "$content_type" "$body")"

    # The markup around the title is ASCII, so the title is lifted out as raw
    # bytes and only then decoded -- the document may be truncated mid-character
    # at TITLE_BYTES, which would poison a whole-body decode.
    raw="$(
        perl -0777 -ne '
            next unless m{<title\b[^>]*>(.*?)</title>}is;
            $t = $1;
            $t =~ s/<[^>]+>//g;
            print $t;
        ' "$body"
    )"
    # An undeclared charset is UTF-8 unless the bytes say otherwise
    if [ -z "$charset" ]; then
        if printf '%s' "$raw" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1; then
            charset="utf-8"
        else
            charset="windows-1252"
        fi
    fi
    title="$(printf '%s' "$raw" | iconv -c -f "$charset" -t UTF-8 2>/dev/null || true)"
    if [ -z "$title" ]; then
        title="$(printf '%s' "$raw" | iconv -c -f UTF-8 -t UTF-8 2>/dev/null || true)"
    fi

    # Entities decode after transcoding, so numeric escapes yield real
    # characters rather than bytes in whatever the source encoding was.
    printf '%s' "$title" | perl -0777 -CSD -ne '
        s/&#x([0-9a-f]+);/chr(hex($1))/gei;
        s/&#([0-9]+);/chr($1)/ge;
        s/&quot;/"/gi;
        s/&nbsp;/ /gi;
        s/&lt;/</gi;
        s/&gt;/>/gi;
        s/&amp;/&/gi;
        s/\s+/ /g;
        s/^\s+|\s+$//g;
        print;
    '
}

ensure_lol_file() {
    mkdir -p "$(dirname "$LOL_FILE")"
    if [ ! -f "$LOL_FILE" ]; then
        printf 'date,url,title\n' >"$LOL_FILE"
        return
    fi

    local header=""
    IFS= read -r header <"$LOL_FILE" || true
    case "$header" in
        "date,url,title") ;;
        "date,url")
            local tmp
            tmp="$(mktemp)"
            {
                printf 'date,url,title\n'
                tail -n +2 "$LOL_FILE" | awk 'length($0) > 0 { print $0 ",\"\"" }'
            } >"$tmp"
            mv "$tmp" "$LOL_FILE"
            ;;
        *)
            echo "Error: unexpected lol CSV header: $header" >&2
            exit 1
            ;;
    esac
}
ensure_lol_file

URL="${1:-}"
if [ -z "$URL" ]; then
    read -r -p "URL: " URL
fi
if [ -z "$URL" ]; then
    echo "Error: URL cannot be empty"
    exit 1
fi

TITLE="${2:-$(fetch_title "$URL")}"
if [ -n "$TITLE" ]; then
    echo "Title: $TITLE"
else
    echo "Title: not found"
fi

DATE="$(date +"%Y-%m-%d %H:%M:%S %z")"
{
    csv_escape "$DATE"
    printf ','
    csv_escape "$URL"
    printf ','
    csv_escape "$TITLE"
    printf '\n'
} >>"$LOL_FILE"

echo "Added link to $LOL_FILE"
