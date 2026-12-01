#!/bin/bash

# This script updates a DNS A record hosted by Dreamhost to your current IP
# address via the Dreamhost v1 REST API.
#
# =============================================================================
#
# Copyright (c) 2013, Paul Clement
# All rights reserved.
#
# Additional changes and updates as noted via https://github.com/jgabello/dreamhost-dynamic-dns Copyright (c) 2014, Contributing Author
# See LICENSE for more details.

CONFIG_DIR="${XDG_CONFIG_HOME:=$HOME/.config}/dreamhost-dynamicdns" && mkdir -p "$CONFIG_DIR" && chmod 0700 "$CONFIG_DIR"
CONFIG_FILE="$CONFIG_DIR/config.sh"
# Default to IPv4
IP_TYPE="A"
IP4_ONLY="false"

API_BASE="https://api.dreamhost.com/v1"

if [ -f "$HOME/.config/dynamicdns" ]; then
  echo "Migrating to new config location."
  mv "$HOME/.config/dynamicdns" "$CONFIG_FILE"
fi

function usage {
  echo 'usage:  ' "$(basename "$0")" '[-Sdvlh46][-k API Key] [-D Domain] [-r Record] [-i New IP Address] [-L Logging (true/false)]'
}

function help {
  usage
  cat << EOF
  The options are as follows:

    -S Save any options provided via the command line to the configuration file.

    -d Save any options provided via the command line to the configuration file and do not update DNS.

    -h this help text

    -4 IPv4 only (Otherwise will try IPv4 first and then fall back to IPv6)

    -6 IPv6 only. (Only use IPv6)

    -v Enable verbose mode.

    -l Enable list-only mode, showing only current value returned by the Dreamhost API.

    -k API Key
    Dreamhost API Key with dns:read and dns:write permissions.

    -D Domain
    The DNS zone domain (e.g. example.com). The record name (-r) must be
    relative to this domain.

    -r Record
    The DNS record name to update, relative to the domain (e.g. "home" for
    home.example.com, or "@" for the zone apex).

    -i IP Address
    Specify the IPv4 Address to update the Record to.
    If no address is specified, the utility will use dig to
    obtain the current public IPv4 Address of your computer.

    -L (true/false)
    Enables system logging via the logger command. The configuration file sets logging to true by default.

EOF
}

# Function to validate IPv4
function is_ipv4 {
    [[ $1 =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]
}

# Function to validate IPv6
function is_ipv6 {
    [[ $1 =~ ^([0-9a-fA-F]{0,4}:){1,7}[0-9a-fA-F]{0,4}$ ]]
}

# Function to get IP from a given service and DNS resolver
function get_ip {
  local this_IPV=$1
  local this_IP_TYPE
  if [[ "$this_IPV" == 4 ]]; then
    this_IP_TYPE="A"
  else
    this_IP_TYPE="AAAA"
  fi
  if [ "$VERBOSE" = "true" ]; then
    echo "No IP Address provided, obtaining public IP" >&2
  fi
  # Try multiple resolvers (in case they don't respond)
  RESOLVERS="
    o-o.myaddr.l.google.com:ns1.google.com:TXT
    myip.opendns.com:resolver1.opendns.com:$this_IP_TYPE
    whoami.akamai.net:ns1-1.akamaitech.net:$this_IP_TYPE
    o-o.myaddr.l.google.com:ns2.google.com:TXT
    myip.opendns.com:resolver2.opendns.com:$this_IP_TYPE
    o-o.myaddr.l.google.com:ns3.google.com:TXT
    myip.opendns.com:resolver3.opendns.com:$this_IP_TYPE
    o-o.myaddr.l.google.com:ns4.google.com:TXT
    myip.opendns.com:resolver4.opendns.com:$this_IP_TYPE
  "

  local IP=""
  for ENTRY in $RESOLVERS; do
    IFS=':' read -r OWN_HOSTNAME RESOLVER DNS_RECORD <<< "$ENTRY"
    if [ "$VERBOSE" = "true" ]; then
      echo "Running: dig -$this_IPV +short $DNS_RECORD $OWN_HOSTNAME @$RESOLVER" >&2
    fi
    if IP=$(dig -"$this_IPV" +short "$DNS_RECORD" "$OWN_HOSTNAME" @"$RESOLVER" 2>/dev/null) && [ -n "$IP" ]; then
      break
    fi
    logStatus "notice" "Failed to obtain current IP$this_IPV address using $RESOLVER"
  done

  IP=${IP//\"/}

  echo "$IP"
}


function createConfigurationFile {
  umask 077
  cat << EOF > "$CONFIG_FILE"
# Dreamhost Dynamic DNS Updater Configuration file.  This file
# allows you to set the basic parameters to update Dreamhost
# dynamic dns without command line options.
# There are four basic parameters:
#
# KEY
# This parameter is your Dreamhost API Key.  The parameter should
# be specified as a STRING.  Your API KEY must be granted the following
# permissions in the Dreamhost webpanel:
# - dns:read
# - dns:write

KEY=

# DOMAIN
# The DNS zone that contains the record you wish to update
# (e.g. example.com).

DOMAIN=

# RECORD
# The DNS record name relative to DOMAIN (e.g. "home" for home.example.com,
# or "@" for the zone apex).

RECORD=

# LOGGING
# Logging enables script output to the system log in OSX or Linux
# This parameter accepts a BOOLEAN.  By default this parameter is
# set to "true".
#

LOGGING=true
EOF

  return 0
}

function logStatus {
  local LEVEL=$1
  local MESSAGE=$2
  if [ "$LOGGING" = "true" ]; then
    if [ "$LEVEL" = "error" ]; then
      logger -p syslog.err -t "$(basename "$0")" "$MESSAGE"
    elif [ "$LEVEL" = "notice" ]; then
      logger -p syslog.notice -t "$(basename "$0")" "$MESSAGE"
    elif [ "$LEVEL" = "alert" ]; then
      logger -p syslog.alert -t "$(basename "$0")" "$MESSAGE"
    fi
  fi
  if [ "$VERBOSE" = "true" ]; then
    echo "$(basename "$0")" "$MESSAGE"
  fi
  return 0
}

function saveConfiguration {
  if [ -n "$1" ]; then
    sed -i -e "s/^KEY=.*$/KEY=$1/" "$CONFIG_FILE"
    if [ "$VERBOSE" = "true" ]; then
      echo "Saving KEY to configuration file"
    fi
  fi

  if [ -n "$2" ]; then
    sed -i -e "s/^DOMAIN=.*$/DOMAIN=$2/" "$CONFIG_FILE"
    if [ "$VERBOSE" = "true" ]; then
      echo "Saving DOMAIN to configuration file"
    fi
  fi

  if [ -n "$3" ]; then
    sed -i -e "s/^RECORD=.*$/RECORD=$3/" "$CONFIG_FILE"
    if [ "$VERBOSE" = "true" ]; then
      echo "Saving RECORD to configuration file"
    fi
  fi

  if [ -n "$4" ]; then
    sed -i -e "s/^LOGGING=.*$/LOGGING=$4/" "$CONFIG_FILE"
    if [ "$VERBOSE" = "true" ]; then
      echo "Saving LOGGING to configuration file"
    fi
  fi
  return 0
}

# Make an authenticated API request using curl or wget.
# Usage: apiRequest METHOD PATH [JSON_BODY]
# Outputs the response body to stdout; returns the HTTP status code via $API_HTTP_STATUS.
# No external tools (mktemp, cat, rm) are used.
API_HTTP_STATUS=""
function apiRequest {
  local METHOD=$1
  local REQPATH=$2
  local BODY=${3:-}
  local URL="$API_BASE$REQPATH"

  if [ "$VERBOSE" = "true" ]; then
    printf 'API %s %s\n' "$METHOD" "$URL" >&2
    [ -n "$BODY" ] && printf 'Body: %s\n' "$BODY" >&2
  fi

  local RAW HTTP_STATUS RESPONSE
  if [ "$POSTPROCESS" = "curl" ]; then
    # -w appends the 3-digit HTTP status after a sentinel we can split on.
    # Using a sentinel avoids ambiguity with newlines in the JSON body.
    local SENTINEL="---HTTP_STATUS---"
    if [ -n "$BODY" ]; then
      RAW=$("$POSTPROCESS_BIN" -s -w "${SENTINEL}%{http_code}" -X "$METHOD" \
        -H "Authorization: Bearer $KEY" \
        -H "Content-Type: application/json" \
        -H "Accept: application/json" \
        --data "$BODY" \
        "$URL")
    else
      RAW=$("$POSTPROCESS_BIN" -s -w "${SENTINEL}%{http_code}" -X "$METHOD" \
        -H "Authorization: Bearer $KEY" \
        -H "Accept: application/json" \
        "$URL")
    fi
    HTTP_STATUS="${RAW##*"${SENTINEL}"}"
    RESPONSE="${RAW%"${SENTINEL}"*}"
  elif [ "$POSTPROCESS" = "wget" ]; then
    # wget --server-response writes headers to stderr.
    # Run twice: once to capture headers (and status), once for the body.
    local WGET_HEADERS
    if [ -n "$BODY" ]; then
      WGET_HEADERS=$("$POSTPROCESS_BIN" -O /dev/null -q \
        --server-response \
        --method="$METHOD" \
        --header="Authorization: Bearer $KEY" \
        --header="Content-Type: application/json" \
        --header="Accept: application/json" \
        --body-data="$BODY" \
        "$URL" 2>&1)
      RESPONSE=$("$POSTPROCESS_BIN" -O- -q \
        --method="$METHOD" \
        --header="Authorization: Bearer $KEY" \
        --header="Content-Type: application/json" \
        --header="Accept: application/json" \
        --body-data="$BODY" \
        "$URL" 2>/dev/null)
    else
      WGET_HEADERS=$("$POSTPROCESS_BIN" -O /dev/null -q \
        --server-response \
        --method="$METHOD" \
        --header="Authorization: Bearer $KEY" \
        --header="Accept: application/json" \
        "$URL" 2>&1)
      RESPONSE=$("$POSTPROCESS_BIN" -O- -q \
        --method="$METHOD" \
        --header="Authorization: Bearer $KEY" \
        --header="Accept: application/json" \
        "$URL" 2>/dev/null)
    fi
    HTTP_STATUS=$(printf '%s' "$WGET_HEADERS" \
      | grep -o 'HTTP/[0-9.]* [0-9]*' | tail -1 | grep -o '[0-9]*$')
  else
    logStatus "error" "Missing Dependency -- wget or curl"
    exit 1
  fi

  API_HTTP_STATUS="$HTTP_STATUS"
  printf '%s\n' "$RESPONSE"
}

# Poll a task until it reaches a terminal state or times out.
# Usage: waitForTask TASK_ID
# Returns 0 on success, 1 on failure/timeout.
function waitForTask {
  local TASK_ID=$1
  local ATTEMPTS=0
  local MAX_ATTEMPTS=30
  local SLEEP_SECS=2

  while [ $ATTEMPTS -lt $MAX_ATTEMPTS ]; do
    local TASK_RESP
    TASK_RESP=$(apiRequest GET "/tasks/$TASK_ID")
    local STATUS
    STATUS=$(echo "$TASK_RESP" | grep -o '"status":"[^"]*"' | head -1 | sed 's/"status":"//;s/"//')

    if [ "$VERBOSE" = "true" ]; then
      printf 'Task %s status: %s\n' "$TASK_ID" "$STATUS" >&2
    fi

    case "$STATUS" in
      success)
        return 0
        ;;
      failure|died|killed|canceled)
        logStatus "error" "Task $TASK_ID ended with status: $STATUS"
        return 1
        ;;
      scheduled|running)
        sleep $SLEEP_SECS
        ATTEMPTS=$((ATTEMPTS + 1))
        ;;
      *)
        logStatus "error" "Task $TASK_ID returned unexpected status: $STATUS"
        return 1
        ;;
    esac
  done

  logStatus "error" "Timed out waiting for task $TASK_ID"
  return 1
}

# List the current DNS record for $DOMAIN / $RECORD of type $IP_TYPE.
# Outputs the full record JSON object to stdout (the first match).
function listRecord {
  local KEY=$1
  local DOMAIN=$2
  local RECORD=$3

  local LIST_RESP
  LIST_RESP=$(apiRequest GET "/dns/$DOMAIN?name=$(printf '%s' "$RECORD" | sed 's/@/%40/g')&type=$IP_TYPE")

  if [ "$API_HTTP_STATUS" != "200" ]; then
    logStatus "notice" "Error listing records (HTTP $API_HTTP_STATUS): $LIST_RESP"
    return 1
  fi

  # Extract the first record matching name and type from the data array.
  # The API returns JSON; use grep/sed for lightweight parsing.
  local RECORD_JSON
  RECORD_JSON=$(echo "$LIST_RESP" | grep -o '"name":"'"$RECORD"'"[^}]*"type":"'"$IP_TYPE"'"[^}]*}' | head -1)
  if [ -z "$RECORD_JSON" ]; then
    # Try alternate field order
    RECORD_JSON=$(echo "$LIST_RESP" | grep -o '{[^}]*"type":"'"$IP_TYPE"'"[^}]*"name":"'"$RECORD"'"[^}]*}' | head -1)
  fi

  printf '%s\n' "$RECORD_JSON"
}

# Extract the value field from a record JSON blob.
function extractValue {
  echo "$1" | grep -o '"value":"[^"]*"' | head -1 | sed 's/"value":"//;s/"//'
}

VERBOSE="false"
LISTONLY="false"
# Get Command Line Options
while getopts "L:i:k:D:r:Sdvhl46" OPTS
do
  case $OPTS in
    L)
    if [ "$OPTARG" != "true" ] && [ "$OPTARG" != "false" ]; then
      echo "$(basename "$0")" " Invalid Parameters -- L"
      logStatus "error" "Invalid Parameters -- L"
      usage
      exit 1
    fi
    OPTLOGGING=$OPTARG
    ;;

    4)
    IP_TYPE="A"
    IP4_ONLY="true"
    ;;

    6)
    IP_TYPE="AAAA"
    ;;

    h)
    help
    exit 0
    ;;

    v)
    VERBOSE="true"
    ;;

    k)
    OPTKEY=$OPTARG
    ;;

    l)
    LISTONLY="true"
    ;;

    D)
    OPTDOMAIN=$OPTARG
    ;;

    r)
    OPTRECORD=$OPTARG
    ;;

    i)
    if [[ $OPTARG =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
      OPTIP=$OPTARG
    else
      echo "$(basename "$0")" " Invalid Parameters -- i"
      logStatus "error" "Invalid Parameters -- i"
      usage
      exit 1
    fi
    ;;

    S)
    SAVE="true"
    ;;

    d)
    SAVEONLY="true"
    ;;

    ?)
    usage
    exit 1
    ;;
  esac
done

# Check for Configuration File
if [ ! -f "$CONFIG_FILE" ]; then
  logStatus "notice" "Configuration File Not Found. Creating new configuration file."
  createConfigurationFile
fi

# Load Configuration File
# shellcheck disable=SC1090
source "$CONFIG_FILE"

# Check for dependencies: prefer curl, fall back to wget.
# Store the full path so the correct binary is used even in restricted environments.
if POSTPROCESS_BIN=$(command -v curl 2>/dev/null); then
  POSTPROCESS="curl"
elif POSTPROCESS_BIN=$(command -v wget 2>/dev/null); then
  POSTPROCESS="wget"
else
  echo "$(basename "$0")" "ERROR: Missing dependency -- curl or wget"
  logStatus "error" "Missing Dependency -- curl or wget"
  exit 1
fi
if [ "$VERBOSE" = "true" ]; then
  echo "HTTP client: $POSTPROCESS ($POSTPROCESS_BIN)"
fi

OS_PREREQS=(grep sed dig)

NOT_FOUND=()
for cmd in "${OS_PREREQS[@]}"; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    NOT_FOUND+=("$cmd")
  fi
done

if [ ${#NOT_FOUND[@]} -gt 0 ]; then
  echo "$(basename "$0")" "ERROR: Missing Dependencies: ${NOT_FOUND[*]}"
  logStatus "error" "Missing Dependencies: ${NOT_FOUND[*]}"
  exit 1
fi

# Resolve KEY
if [ -z "$OPTKEY" ]; then
  if [ -z "$KEY" ]; then
    echo "$(basename "$0")" ": missing parameter -- KEY"
    logStatus "error" "Missing Parameter -- KEY"
    usage
    exit 1
  fi
else
  KEY="$OPTKEY"
fi

# Resolve DOMAIN
if [ -z "$OPTDOMAIN" ]; then
  if [ -z "$DOMAIN" ]; then
    echo "$(basename "$0")" ": missing parameter -- DOMAIN"
    logStatus "error" "Missing Parameter -- DOMAIN"
    usage
    exit 1
  fi
else
  DOMAIN="$OPTDOMAIN"
fi

# Resolve RECORD
if [ -z "$OPTRECORD" ]; then
  if [ -z "$RECORD" ]; then
    echo "$(basename "$0")" ": missing parameter -- RECORD"
    logStatus "error" "Missing Parameter -- RECORD"
    usage
    exit 1
  fi
else
  RECORD="$OPTRECORD"
fi

# If RECORD equals DOMAIN (or DOMAIN with trailing dot), the user has set it
# to the FQDN instead of the relative name. Correct it to "@" for the zone apex.
DOMAIN_NODOT="${DOMAIN%.}"
RECORD_NODOT="${RECORD%.}"
if [ "$RECORD_NODOT" = "$DOMAIN_NODOT" ]; then
  if [ "$VERBOSE" = "true" ]; then
    echo "RECORD '$RECORD' matches DOMAIN '$DOMAIN' — using '@' for zone apex" >&2
  fi
  RECORD="@"
# If RECORD ends with ".$DOMAIN", strip the domain suffix to make it relative.
elif [[ "$RECORD_NODOT" == *".$DOMAIN_NODOT" ]]; then
  RECORD="${RECORD_NODOT%."$DOMAIN_NODOT"}"
  if [ "$VERBOSE" = "true" ]; then
    echo "RECORD was a FQDN — using relative name '$RECORD'" >&2
  fi
fi

if [ "$VERBOSE" = "true" ]; then
  echo "Using API Key: $KEY"
  echo "Updating domain: $DOMAIN  record: $RECORD"
fi

if [ "$SAVE" == "true" ] || [ "$SAVEONLY" == "true" ]; then
  saveConfiguration "$OPTKEY" "$OPTDOMAIN" "$OPTRECORD" "$OPTLOGGING"
fi

if [ "$SAVEONLY" == "true" ]; then
  if [ "$VERBOSE" = "true" ]; then
    echo "Saving Configuration File and Exiting"
  fi
  exit 0
fi

# Determine the target IP address
if [ -z "$OPTIP" ]; then
  if [[ $IP_TYPE == "A" ]]; then
    IP=$(get_ip 4)
    if ! is_ipv4 "$IP"; then
      if [[ "$IP4_ONLY" == "true" ]]; then
        logStatus "error" "Failed to obtain current IPv4 address. No fallback to IPv6"
        exit 3
      else
        echo "Attempting IPv6 as IPv4 failed" >&2
        IP_TYPE="AAAA"
        IP=$(get_ip 6)
        if ! is_ipv6 "$IP"; then
          logStatus "error" "Failed to obtain current IPv4 OR IPv6 address"
          exit 3
        fi
      fi
    fi
  else
    IP=$(get_ip 6)
    if ! is_ipv6 "$IP"; then
      logStatus "error" "Failed to obtain current IPv6 address"
      exit 3
    fi
  fi
  if [ "$VERBOSE" = "true" ]; then
    echo "Found current public IP: $IP" >&2
  fi
else
  IP="$OPTIP"
fi

# -------------------------------
# Main execution

CURRENT_RECORD_JSON=$(listRecord "$KEY" "$DOMAIN" "$RECORD")

if [ "$LISTONLY" == "true" ]; then
  if [ -z "$CURRENT_RECORD_JSON" ]; then
    echo "No $IP_TYPE record found for $RECORD in $DOMAIN"
    logStatus "error" "Record '$RECORD' not found in domain '$DOMAIN'"
    exit 1
  fi
  CURRENT_VALUE=$(extractValue "$CURRENT_RECORD_JSON")
  echo "Current record: $RECORD.$DOMAIN $IP_TYPE $CURRENT_VALUE"
  exit 0
fi

# Updating the record
if [ -z "$CURRENT_RECORD_JSON" ]; then
  # No existing record — create one
  if [ "$VERBOSE" = "true" ]; then
    echo "No existing record found. Creating $RECORD.$DOMAIN $IP_TYPE $IP" >&2
  fi

  if [[ "$IP_TYPE" == "A" ]]; then
    CREATE_BODY='{"records":[{"name":"'"$RECORD"'","type":"A","fields":{"ip":"'"$IP"'"}}]}'
  else
    CREATE_BODY='{"records":[{"name":"'"$RECORD"'","type":"AAAA","fields":{"ip":"'"$IP"'"}}]}'
  fi

  CREATE_RESP=$(apiRequest POST "/dns/$DOMAIN" "$CREATE_BODY")

  if [ "$API_HTTP_STATUS" != "202" ]; then
    logStatus "alert" "Failed to create record (HTTP $API_HTTP_STATUS): $CREATE_RESP"
    exit 4
  fi

  TASK_ID=$(echo "$CREATE_RESP" | grep -o '"taskId":"[^"]*"' | head -1 | sed 's/"taskId":"//;s/"//')
  if ! waitForTask "$TASK_ID"; then
    logStatus "alert" "Task failed while creating record"
    exit 4
  fi

  logStatus "notice" "Record created successfully"
  exit 0
fi

CURRENT_VALUE=$(extractValue "$CURRENT_RECORD_JSON")

if [ "$CURRENT_VALUE" = "$IP" ]; then
  logStatus "notice" "Record up to date"
  exit 0
fi

# Existing record differs — use the update endpoint (atomic, no delete risk)
if [ "$VERBOSE" = "true" ]; then
  printf 'Updating %s.%s %s from %s to %s\n' "$RECORD" "$DOMAIN" "$IP_TYPE" "$CURRENT_VALUE" "$IP" >&2
fi

if [[ "$IP_TYPE" == "A" ]]; then
  UPDATE_BODY='{"currentRecord":{"name":"'"$RECORD"'","type":"A","value":"'"$CURRENT_VALUE"'"},"newRecord":{"name":"'"$RECORD"'","type":"A","fields":{"ip":"'"$IP"'"}}}'
else
  UPDATE_BODY='{"currentRecord":{"name":"'"$RECORD"'","type":"AAAA","value":"'"$CURRENT_VALUE"'"},"newRecord":{"name":"'"$RECORD"'","type":"AAAA","fields":{"ip":"'"$IP"'"}}}'
fi

UPDATE_RESP=$(apiRequest PUT "/dns/$DOMAIN" "$UPDATE_BODY")

if [ "$API_HTTP_STATUS" != "202" ]; then
  logStatus "alert" "Failed to update record (HTTP $API_HTTP_STATUS): $UPDATE_RESP"
  exit 4
fi

TASK_ID=$(echo "$UPDATE_RESP" | grep -o '"taskId":"[^"]*"' | head -1 | sed 's/"taskId":"//;s/"//')
if ! waitForTask "$TASK_ID"; then
  logStatus "alert" "Task failed while updating record"
  exit 4
fi

logStatus "notice" "Record updated successfully"

# Woohoo! We're exiting cleanly
exit 0
