# Dreamhost Dynamic DNS Script

============================

## A Dynamic DNS updater for use with the Dreamhost API

---

This script updates a DNS A record hosted by Dreamhost to your current IP
address via the [Dreamhost v1 REST API][apidocs].

You need to have generated an API key from the [web panel][panel] with
the following permissions:

```
- dns:read
- dns:write
```

> **Note:** Legacy API keys (used with the old `api.dreamhost.com` form-POST
> interface) are **not** compatible with the new REST API. Create a new API key
> in the [API Keys dashboard][panel].

This script is dependant on the following executables:
`bash` (this is a bash script after all), `curl` or `wget`,
`grep`, `sed`, and `dig`.

## Usage

---

The script can be run using either command line options or a configuration file.
A sample configuration file is found below.

## SYNOPSIS

`dynamicdns.bash [-Sdvlh46][-k API Key]
 [-D Domain] [-r Record] [-i New IP Address] [-L Logging (true/false)]`

## DESCRIPTION

The `dynamicdns.bash` utility reads a configuration file or command-line options
to update DNS records for a Dreamhost account.  Options provided at the command
line override any options specified within the configuration file.

The options are as follows:

>__-S__ Save any options provided via the command line
> to the configuration file.  
>
>__-d__ Save any options provided via the command line to the configuration file
> and do not update DNS.  
>
>__-v__ Enable verbose mode.  
>
>__-l__ Enable list-only mode, showing only current value returned
> by the Dreamhost API.  
>
>__-h__ Help text
>
>__-4__ IPv4 only (Otherwise will try IPv4 and then fall back to IPv6)
>
>__-6__ IPv6 only mode.
>
>__-k__ \<*API Key*\>  
> Dreamhost API Key with the permissions `dns:read` and `dns:write`.
>
>__-D__ \<*Domain*\>
> The DNS zone that contains the record to update (e.g. `example.com`).
> This is stored as `DOMAIN` in the configuration file.
>
>__-r__ \<*Record*\>
> The DNS record name, **relative to the domain** (e.g. `home` for
> `home.example.com`, or `@` for the zone apex).  
> This is stored as `RECORD` in the configuration file.
>
>__-i__ \<*IP Address*\>
> Specify the IPv4 Address to update the Record to.  
> If no address is specified, the utility will use __dig__ to
> obtain the current public IPv4 Address of your computer.  
>
>__-L__ \<*(true/false)*\>
> Enables system logging via the __logger__ command.
> The configuration file sets logging to *true* by default.

## CONFIGURATION FILE

The configuration file is created automatically on first run at:

```
~/.config/dreamhost-dynamicdns/config.sh
```

A minimal configuration looks like this:

```sh
KEY=your_api_key_here
DOMAIN=example.com
RECORD=home
LOGGING=true
```

This would update the A record for `home.example.com`.
To update the zone apex (`example.com` itself), set `RECORD=@`.

## RUNNING WITH CRON

You can easily add this to your crontab with an entry like

```
@hourly ~/bin/dreamhost-dynamic-dns/dynamicdns.bash
```

## Changes from the legacy API

The script has been updated to use the Dreamhost v1 REST API, which replaces
the legacy form-POST API. The main practical changes are:

- **New API key required.** Legacy keys do not work with the REST API.
  Create a fresh key with `dns:read` and `dns:write` permissions.
- **`RECORD` is now relative.** The old API accepted a fully qualified record
  name (e.g. `home.example.com`). The new API requires the domain to be given
  separately (`DOMAIN=example.com`) and the record name to be relative
  (`RECORD=home`). Update your configuration file and any cron arguments
  accordingly.
- **Atomic updates.** The old API had no update endpoint, so the script had to
  delete the record and re-add it — with a window where the record could go
  missing. The new API provides a native update operation, so that risk is gone.
- **`uuidgen` no longer required.** The dependency has been removed.

## TODO

---

- Allow disabling of error logging

[apidocs]: https://api.dreamhost.com
[panel]: https://panel.dreamhost.com/?tree=api.dashboard
