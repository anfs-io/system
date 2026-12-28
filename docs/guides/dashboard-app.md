# Put the dashboard in your Dock, on your desktop and on your phone

The anfs dashboard (the ui) is a web app your browser can install: it then opens in a window of
its own, from the Dock, the app launcher or your phone's Home Screen, with the number of things
waiting on you on its icon. It can also tell you, as a notification, when a message or an
approval is waiting, on your phone too. Nothing else is installed: the dashboard still runs on
your computer (`anfs ui status` says where), and the browser keeps only its scripts and a page
that says what to do when the dashboard does not answer.

## What you need first

- The dashboard running on your computer: `anfs ui up` (`anfs ui status` says whether it
  answers, at <http://127.0.0.1:9292>).
- For your phone or another computer: the dashboard served on your tailnet over HTTPS (tsm's
  `tsm serve apply`, the entry `/: http://127.0.0.1:9292` in `~/.config/tailscale/serve.yml`; the
  [Grafana guide](grafana-on-the-tailnet.md) shows the file), opened at
  `https://<your computer>.<your tailnet>.ts.net`. A phone needs HTTPS: the tailnet's plain
  address will not install or notify.

## Install it

**On a Mac, with Safari** (macOS 14 or later): open the dashboard, then **File › Add to Dock**.
It gets its own window and Dock icon, and its notifications come under its own name.

**On a Mac or on Debian, with Chrome**: open the dashboard, then the install icon at the right of
the address bar (or **⋮ › Cast, save and share › Install page as app**). On Debian it is then in
your desktop's app launcher. The installed window has its own back, forward and reload at the
top, and shows a link's address at its foot when you point at it.

**On an iPhone or iPad** (iOS 16.4 or later): open the tailnet's address in Safari, then **Share ›
Add to Home Screen**. Open it from the Home Screen from then on: only the Home Screen app can be
notified.

Press and hold (or right-click) the icon for its shortcuts: **Waiting on you** and **Messages**.

## The number on its icon

The icon shows how many things wait on you: items that need you, questions asked of you and
notices you owe an answer, the same count as Work in the dashboard's rail. It changes each time a
page of the dashboard is drawn, and goes away at 0; a notification that carries the count (`anfs
notify --badge`) sets it too, while the app is closed. Safari on the Mac and iPhone shows it once
you allowed the app's notifications.

## Answer messages and approvals

**Waiting on you** lists the messages for you under the items, each with its answers as buttons:
an approval's **Approve** and **Refuse**, unhandled work's **Redispatch** and **Dismiss**. A
button asks first, then runs `agm message answer <id> <answer>` (hover it to see the command), and
the page shows it running, then drops the message once it is answered. When agm does not take the
answer, its reason is shown under the buttons: a policy change, or a push your approvals keep for
you, is typed back at a terminal (`agm message answer <id> approve` there). Only a person who may
change things (this computer, or a tailnet login the writers list) gets the buttons enabled.

## When it does not answer

If the dashboard is not running (or your phone is not on the tailnet), the app shows a page that
says so, with the command to start it (`anfs ui up`), instead of the browser's error. It tries
again every few seconds and opens the dashboard as soon as it answers.

When a new version of the dashboard starts (after `anfs upgrade`, or `anfs ui restart`), open
pages reload themselves at the first quiet moment: not while you are typing into a form or have a
dialog open; then at the next page you open.

## Be notified of messages and approvals

Each browser that should be notified asks for it itself: open **Notifications** (in the rail's
Observe), then **Notify me here**, and allow notifications when the browser asks. The list on the
same page is every browser this computer notifies; **Remove** stops one. Only a person who may
change things (this computer, or a tailnet login the writers list) can turn it on.

What is sent: a title (`anfs: 2 approvals waiting`) and the page to open, through the browser's
own push service (Apple's, Google's or Mozilla's), encrypted so only your browser can read it.
Clicking the notification opens the dashboard there.

### Once per computer: the key pair

Push needs a key pair that identifies your computer to the push services. It lives in your
secrets manager, never in a file of anfs's; `anfs notification show` says whether it is found
(`Web push: ready`).

1. Make the pair (prints two lines, nothing written to disk):

   ```sh
   key=$(openssl ecparam -name prime256v1 -genkey -noout)
   b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
   echo "ANFS_NOTIFY_VAPID_PRIVATE_KEY=$(printf '%s\n' "$key" | openssl ec -outform DER 2>/dev/null | tail -c +8 | head -c 32 | b64url)"
   echo "ANFS_NOTIFY_VAPID_PUBLIC_KEY=$(printf '%s\n' "$key" | openssl ec -pubout -outform DER 2>/dev/null | tail -c 65 | b64url)"
   unset key
   ```

2. Put both values in your secrets manager under those two names (with the extensions' vsm and
   fnox: `vsm secret create ANFS_NOTIFY_VAPID_PRIVATE_KEY`, which asks for the value without
   showing it, then the same for the public key).
3. Tell anfs how to read them: `anfs config set ANFS_SECRETS_CMD=fnox`, a command that prints a
   secret with `get <NAME>` (first check that `fnox get ANFS_NOTIFY_VAPID_PUBLIC_KEY` prints it
   from your home directory: anfsd runs `anfs notification send` from there, not from your shell).
   Optionally `anfs config set ANFS_NOTIFY_VAPID_SUBJECT=mailto:you@example.com`, a contact the
   push services may use (the default is `https://anfs.io`).
4. `anfs notification show` says `Web push: ready`; then **Notify me here** in each browser, and
   `anfs bus test` tries the whole path through anfsd.

### Which events notify you

What reaches you is what your spaces turn on, as for the computer's own notifications: a rule in
the space's `space.yml`, for example

```yaml
anfsd:
  routes:
    - {on: {type: message.sent, data: {kind: note}}, notify: person}    # a note for a space's coordinator
    - {on: {type: message.sent, data: {kind: report}}, notify: person}  # a report for it
    - {on: approval.requested, notify: person}                          # an approval waiting on you
```

An ask is a `message.sent` of kind `approval` and then its `approval.requested`: a bare
`on: message.sent` would tell you of it twice. Each `data:` value is one glob, so a kind is a rule.

`anfs notification send 'anfs: test' 'a test'` tries it at once (every browser in the list, and this
computer's own notification); `ANFS_NOTIFY=off` in `anfs config` stops both.
