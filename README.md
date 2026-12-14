# `docker-tws`

Docker image for <a href="https://www.interactivebrokers.com/">Interactive
Brokers</a> TWS hosted by <a href="https://github.com/IbcAlpha/IBC">IBC</a>
running under <a href="https://www.tightvnc.com/">TightVNC</a>.

* User configuration is cleanly separated, allowing one computer to serve many
  accounts, store configuration in <a
  href="https://kubernetes.io/">Kubernetes</a> secrets, and for
  one-size-fits-all images to exist on <a
  href="https://hub.docker.com/repository/docker/dockertws/dockertws">Docker
  Hub</a>.

* In line with Kubernetes best practice, IBC and TWS logs are redirected to
  container stdout.

* Docker Hub images are completely transparent, except for upload credentials. CI
  configuration is checked in, and the build log for each cryptographic image
  digest can be audited via <a
  href="https://github.com/docker-tws/docker-tws/actions">GitHub Actions</a>.

* TWS auto-restart is supported. If TWS exits, the container will search for a
  replacement Java process and continue running when one is found.

* [krallin/tini](https://github.com/krallin/tini) is used to avoid stray TWS
  zombie processes accumulating over auto-restarts.

* Running multiple TWS containers within one Kubernetes pod is supported, to
  allow real time market data to be shared between live and paper trading
  accounts.


## Usage

```
docker run \
    --rm -it \
    -e VNC_PASSWORD=123 \
    -p 127.0.0.1:5900:5900 \
    -p 127.0.0.1:7496:7496 \
    dockertws/dockertws:ci
```

Optionally supply credentials using:

```
    -e IBC_USERNAME=myuser123
    -e IBC_PASSWORD=OpenSesame
```

Optionally supply `jts.ini` and `tws.xml` from an existing TWS installation
using:

```
    -v /path/to/jts.ini:/conf/jts.ini:ro
    -v /path/to/tws.xml:/conf/tws.xml:ro
```

### Extracting `jts.ini` and `tws.xml`

For each account you intend to use the image with, login to TWS from a desktop
computer, or simply start the container and login through it. Repeat for each
desired account. Now grab `jts.ini` from your installation, which will contain
a list of encoded account usernames `docker-tws` needs to know where to copy
`tws.xml` to.

Simply grab `tws.xml` after you have finished customizing it. If you created
the files inside a Docker image, use something like `docker cp` to extract
them.


## Exposed Ports

<table>

<tr>
<th>Port
<th>Description

<tr>
<td><code>5900</code> / <code>5901</code>
<td>VNC display (modify using <code>VNC_DISPLAY</code> option)

<tr>
<td><code>7462</code> / <code>7463</code>
<td>IBC telnet server

<tr>
<td><code>7496</code>
<td>TWS API live trading account

<tr>
<td><code>7497</code>
<td>TWS API paper trading account (modify using <code>TWS_API_PORT</code>)

</table>


## Volumes

All paths are optional.

<table>

<tr>
<th>Path
<th>Description

<tr>
<td><code>/conf</code>
<td>Read-only directory of configuration files to install. Usable as a Docker
    or Kubernetes volume

<tr>
<td><code>/conf/jts.ini</code>
<td>File to install as <code>~tws/Jts/jts.ini</code>

<tr>
<td><code>/conf/tws.xml</code> or <code>tws.xml.gz</code> or <code>tws.xml.zst</code>
<td>File to install as <code>~tws/Jts/[profile]/tws.xml</code>. If provided,
    <code>jts.ini</code> must also be provided, as it is needed to detect the
    profile name.<br>
    <br>
    To fit the XML in a Kubernetes secret it is likely necessary to compress
    it. The image supports <code>zstd</code> specifically for this task, which
    outperforms gzip by a factor of 2, which in some cases may be required.
    Recommended command line: <code>zstd -19 tws.xml</code>

<tr>
<td><code>/home/tws</code>
<td>Home directory that can be mapped to a shared volume such as a Kubernetes
    <code>emptyDir</code>. On initial startup, the directory is locked and a
    pristine TWS is copied into it, if it was previously empty. See
    <strong>Simultaneous Live/Paper Containers</strong> for details.

<tr>
<td><code>/home/tws/Jts</code>
<td>Per-container application directory that can be mapped to a private volume
    such as a Kubernetes <code>emptyDir</code>. On initial startup, the
    directory is populated with a pristine copy of TWS, if it was previously
    empty. pristine TWS is copied into it, if it was previously empty. See
    <strong>Simultaneous Live/Paper Containers</strong> for details.
    <p>&nbsp;
    <p>
    Avoid storing this volume persistently, as the TWS program code is copied
    into it, complicating the task of upgrading TWS version in use.

</table>


## Simultaneous Live/Paper Containers

Your live account and the paper account associated with it may be used
simultaneously, with both receiving real-time market data, so long as both are
used on the same computer. TWS uses a fingerprinting mechanism to verify this,
which breaks if the accounts run in different pods, possibly due to changes in
container IP or MAC addresses.

However, by hosting both instances as containers within the same Kubernetes
pod, with a shared volume mapped over `/home/tws`, and a per-container private
`emptyDir` volume mapped over `/home/tws/Jts`, the check succeeds and it
becomes possible to host this configuration with unattended logins, VNC and
restarts for both accounts.

The `emptyDir` mapping over `/home/tws/Jts` is necessary since it seems
impossible to change the location of `/home/tws/Jts/jts.ini`, causing a race at
startup as the copies of IBC running in each pod update this file to configure
their associated trading mode.


#### Example

An example "combined live/paper" Kubernetes configuration as described below is
supplied in [example/tws-combined.yml](example/tws-combined.yml).


#### Paper Account Setup

Ensure your paper trading account is configured to share real-time market data.

1. From the Interactive Brokers web app, click the burger menu in the top left
2. Choose "Settings" from near the bottom
3. Choose "Account Settings" from the sub-menu
4. Click the gear icon next to "Paper Trading Account" in the right-hand column
   about one third of the way down
5. Enable the option to share real-time market data
6. Wait a few hours for the configuration change to take effect


#### Container / Volume / Environment Variable Setup

When `docker-tws` starts, if `/home/tws` or `/home/tws/Jts` are empty, they are
initialized from a pristine TWS installation stored in the image. The volumes required are:

* `/home/tws`: an `emptyDir` shared volume mounted in both containers. This
  volume will contain at least a magic `.hwid` file that appears to be part of
  the fingerprinting process.

* `/home/tws/Jts`: an `emptyDir` volume that is private to each container,
  needed to avoid a startup race condition.

* `VNC_DISPLAY` should be set to `1` for the paper trading container, so that
  both VNC servers can share the pod IP address.

* `TWS_API_PORT` should be set to `7497` for the paper trading container, so
  that both API servers can share the pod IP address.


## Upgrading TWS / IBC

The image is built on a machine with good bandwidth, exported to one tar file,
copied to the cluster node and imported straight into its container runtime.
No registry is involved, so the only thing that crosses a slow link is a
single resumable file (782 MB for TWS 10.50.1k).

The commands below assume this variable is set in every shell you use:

```
TAG=tws_10.50.1k_ibc_3.24.2
```


#### 1. Mirror the TWS installer

IBKR only serves the current installer, so each version is kept as a release
asset of this repository.

1. Download the Linux 64-bit installer from the
   [TWS offline stable](https://www.interactivebrokers.com/en/trading/tws-offline-stable.php)
   page.
2. Create a release tagged `tws-<version>` (for example `tws-10.50.1k`) and
   upload the file as `tws-stable-standalone-linux-x64.sh`.
3. Note its checksum: `sha256sum tws-stable-standalone-linux-x64.sh`.


#### 2. Update the `Dockerfile`

Work on a branch named after the versions, such as `tws_10.50.1k-ibc_3.24.2`.

| Build argument | Set it to |
| --- | --- |
| `TWS_VERSION`, `TWS_SHA256` | The release from step 1 and its checksum |
| `IBC_VERSION`, `IBC_SHA256` | The latest [IBC release](https://github.com/IbcAlpha/IBC/releases) and the checksum of `IBCLinux-<version>.zip` |
| `CHROME_VERSION`, `CHROME_SHA256` | Leave alone unless the build can no longer download the pinned version |

Upgrade IBC together with TWS. TWS changes its dialogs between versions, and
an older IBC stops recognising them; the IBC release notes say which TWS
versions each release supports.

Every download is checked against its checksum, so a wrong or replaced file
fails the build instead of ending up in the image.


#### 3. Build and test

Build on an x86_64 Linux host. The TWS installer runs during the build, so do
not build under emulation on an ARM machine.

```
docker build --provenance=false -t tws:$TAG .
```

`--provenance=false` leaves the build attestation out, so the exported file
holds the image and nothing else. Do not pass `--no-cache`: unchanged layers
are then reused from the previous build.

Check that TWS starts, without any credentials:

```
docker run -d --name tws-smoke --shm-size=1g -e IBC_TRADING_MODE=paper tws:$TAG
sleep 60
docker logs tws-smoke 2>&1 | grep 'IBC:' | tail
docker rm -f tws-smoke
```

The log must contain `IBC: detected frame entitled: Login`.

Then log in with the paper account, on a host that can open outbound
connections to IBKR on TCP ports 4000 and 4001:

```
docker run -d --name tws-test --shm-size=1g -p 127.0.0.1:5900:5900 \
    -e IBC_TRADING_MODE=paper -e IBC_USERNAME=... -e IBC_PASSWORD=... \
    -e VNC_PASSWORD=... tws:$TAG
docker logs tws-test 2>&1 | grep 'IBC:' | tail -30
docker rm -f tws-test
```

Logging in here ends the paper session of the running deployment, so do this
while the markets are closed. Remove the container afterwards: the credentials
are stored in its environment.


#### 4. Export

```
docker save tws:$TAG -o $TAG.tar
sha256sum $TAG.tar
```

With Docker's containerd image store the layers inside the tar are already
compressed (782 MB on disk for an image that unpacks to 1.56 GB), so
compressing the file again is not worth it. With the classic image store the
tar is uncompressed; pipe it through `zstd -T0 -19` or `xz -T0` instead and
decompress it on the node before importing.


#### 5. Copy to the cluster node

```
rsync --partial --progress --bwlimit=90K $TAG.tar <node>:<directory>/
```

`--partial` lets an interrupted transfer continue when the same command is run
again. The transfer competes with TWS market data for the node's downstream
bandwidth, so throttle it during market hours or run it while the markets are
closed. The unit of `--bwlimit` depends on the client: `90K` is 90 KB/s with
the `openrsync` shipped in macOS, where a bare number means bytes per second,
while rsync 3.x reads a bare number as KB/s.

On the node, verify the file before importing it:

```
echo "<checksum from step 4>  $TAG.tar" | sha256sum -c -
```


#### 6. Import

For MicroK8s:

```
microk8s ctr image import $TAG.tar
microk8s ctr images ls | grep tws
```

The image is listed as `docker.io/library/tws:<tag>`. Importing does not touch
running pods. Repeat it on every node that may run the pod.


#### 7. Switch

Do this while the markets are closed.

```
kubectl -n tws scale deploy/tws --replicas=0
# set image: docker.io/library/tws:<tag> for both containers in tws-combined.yml
kubectl apply -f tws-combined.yml
kubectl -n tws get pod
kubectl -n tws logs deploy/tws -c live | grep 'IBC:' | tail -30
```

* Scale to zero first. Otherwise the new pod starts while the old one is still
  logged in, and the two sessions of the same account end each other.
* Use the full versioned tag with `imagePullPolicy: IfNotPresent`. An untagged
  image means `latest`, which Kubernetes tries to pull from a registry on
  every pod start.
* Do not use `make k8s-delete` for an upgrade. It also deletes the namespace
  and the secrets holding the credentials and TWS settings.

If `kubectl` fails with `x509: certificate has expired`, the MicroK8s server
certificate has run out. It is valid for one year, which is shorter than the
usual time between upgrades. Renew it on the node and try again:

```
sudo microk8s refresh-certs --check
sudo microk8s refresh-certs --cert server.crt
sudo microk8s refresh-certs --cert front-proxy-client.crt
```

Each command backs up the current certificates and restarts the MicroK8s
services; `sudo microk8s refresh-certs --undo` reverts the last one.


#### 8. Roll back, clean up

To roll back, set the previous tag in `tws-combined.yml` and repeat step 7;
the old image is still on the node. Remove it once the new version has run
without problems for a while:

```
microk8s ctr images rm docker.io/library/tws:<old tag>
```


## Environment Variables

See <a href="https://github.com/IbcAlpha/IBC/blob/master/userguide.md#configuring-ibc">the IBC documentation</a> for a description of IBC settings.

<table>

<tr>
<th>Key
<th>Default
<th>Description

<tr>
<td>JVM_HEAP_SIZE
<td>4096m
<td>Value of `-Xmx` JVM flag in `tws.vmoptions`

<tr>
<td>IBC_USERNAME
<td>
<td>

<tr>
<td>IBC_PASSWORD
<td>
<td>

<tr>
<td>IBC_FIX
<td>no
<td>

<tr>
<td>IBC_FIX_USERNAME
<td>
<td>

<tr>
<td>IBC_FIX_PASSWORD
<td>
<td>

<tr>
<td>IBC_TRADING_MODE
<td>live
<td>

<tr>
<td>IBC_SEND_TWS_LOGS_TO_CONSOLE
<td>yes
<td>If `true`, TWS diagnostic logs will also be sent to the container's stdout

<tr>
<td>IBC_STORE_SETTINGS_ON_SERVER
<td>no
<td>

<tr>
<td>IBC_MINIMIZE_MAIN_WINDOW
<td>no
<td>

<tr>
<td>IBC_MAXIMIZE_MAIN_WINDOW
<td>yes
<td>

<tr>
<td>IBC_EXISTING_SESSION_DETECTED
<td>manual
<td>

<tr>
<td>IBC_ACCEPT_INCOMING_CONNECTION
<td>accept
<td>

<tr>
<td>IBC_SHOW_ALL_TRADES
<td>no
<td>

<tr>
<td>IBC_READONLY_LOGIN
<td>no
<td>

<tr>
<td>IBC_READONLY_API
<td>
<td>

<tr>
<td>IBC_ACCEPT_NON_BROKERAGE_WARNING
<td>yes
<td>

<tr>
<td>IBC_AUTO_CLOSEDOWN
<td>yes
<td>

<tr>
<td>IBC_CLOSEDOWN_AT
<td>
<td>

<tr>
<td>IBC_ALLOW_BLIND_TRADING
<td>no
<td>

<tr>
<td>IBC_DISMISS_PASSWORD_EXPIRY
<td>no
<td>

<tr>
<td>IBC_DISMISS_NSE_COMPLIANCE
<td>yes
<td>

<tr>
<td>IBC_SAVE_TWS_SETTINGS_AT
<td>
<td>

<tr>
<td>IBC_CONTROL_FROM
<td>172.17.0.1
<td>

<tr>
<td>IBC_COMMAND_PROMPT
<td>IBC&gt;
<td>

<tr>
<td>IBC_SUPPRESS_INFO_MESSAGES
<td>yes
<td>

<tr>
<td>IBC_LOG_COMPONENTS
<td>never
<td>

<tr>
<td>TWS_API_PORT
<td>
<td>If set, the provided <code>tws.xml</code> is rewritten during container
    startup, to replace its API port with the specified value. This allows you
    to manage a single <code>tws.xml</code>, with the conflicting setting
    preventing it running multiple times within a single Kubernetes pod handled
    automatically.

<tr>
<td>TWS_LOGOFF_TIME
<td>
<td>If set, the provided <code>tws.xml</code> is rewritten during container
    startup, to replace its auto-logoff time with the specified value. This
    may help avoid a race during startup where both paper and live TWS
    instances attempt to write their authentication tokens to the same file on
    disk, causing one or the other instance to attempt to log in using the
    incorrect mode, or reusing an expired token. This allows your to manage a
    single <code>tws.xml</code>, with the conflicting setting preventing it
    running multiple times within a single Kubernetes pod handled
    automatically.

<tr>
<td>JDWP_PORT
<td>
<td>Enable JDWP on port.

<tr>
<td>TZ
<td>America/New_York
<td>Container <a
    href="https://en.wikipedia.org/wiki/List_of_tz_database_time_zones">timezone</a>,
    used by TWS to render timestamps

<tr>
<td>VNC_DISPLAY
<td><em>0</em>
<td>VNC X11 display. This is exposed to allow running multiple TWS instances
    within one Kubernetes pod, where the network interface is shared.

<tr>
<td>VNC_PASSWORD
<td><em>(random)</em>
<td>VNC server password. If unspecified, a random password is
    logged to stdout

<tr>
<td>VNC_NAME
<td>tws-<em>tradingmode</em>-<em>username</em>
<td>VNC desktop name

<tr>
<td>VNC_DEPTH
<td>24
<td>VNC desktop color depth

<tr>
<td>VNC_GEOMETRY
<td>1920x1080
<td>VNC desktop resolution

<tr>
<td>X11_ROOT_COLOR
<td>#36648B
<td><kbd>xsetroot</kbd> background color

</table>


## Base System

Ubuntu 20.04

<table>

<tr>
<th>Package
<th>Description

<tr>
<td><code>wget</code>
<td>Used to fetch TWS installer

<tr>
<td><code>ca-certificates</code>
<td>Inherited from original docker-tws reop

<tr>
<td><code>tightvncserver</code>
<td>The VNC server

<tr>
<td><code>openbox</code>
<td>The window manager

<tr>
<td><code>xterm</code>
<td>Terminal emulator

<tr>
<td><code>google-chrome-stable</code>
<td>Allows account management, audit trail, 3D volatility surface to be opened

<tr>
<td><code>unzip</code>
<td>Used to extract IBC

<tr>
<td><code>openjfx</code>
<td>Needed at least for online help, "No toolkit found" exception in logs otherwise

<tr>
<td><code>openjdk-8-jre</code>
<td>Possibly optional, or required otherwise data feeds fail to connect

<tr>
<td>libnss3
<td>Required for Google Chrome

<tr>
<td>libnspr4
<td>Required for Google Chrome

<tr>
<td>fonts-liberation
<td>Required for Google Chrome

<tr>
<td>fonts-dejavu-core
<td>Required for TWS

<tr>
<td>fonts-dejavu-extra
<td>Required for TWS

<tr>
<td>libasound2
<td>Required for sound playback

<tr>
<td>libavcodec58
<td>Required for sound playback

<tr>
<td>libavformat58
<td>Required for sound playback

<tr>
<td>libappindicator3-1
<td>Required for Google Chrome

<tr>
<td>libgbm1
<td>Required for Google Chrome

<tr>
<td>libxslt1.1
<td>Required for JavaFX WebKit (iBot, various other TWS embedded web views)

<tr>
<td>libxss1
<td>Required for Google Chrome

<tr>
<td>xdg-utils
<td>Required for Google Chrome

<tr>
<td>zstd
<td>Settings file decompression

</table>
