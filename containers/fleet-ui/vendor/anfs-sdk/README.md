# anfs-sdk (Ruby)

The Ruby client of anfs's toolkit API; what the SDKs are, the schema, the stability policy:
[the repo's README](https://github.com/anfs-io/sdk/blob/main/README.md).

## Use

```ruby
require "anfs/sdk"

anfs = Anfs.client                      # ANFS_RPC_URL/ANFS_RPC_TOKEN, else a pipe to `anfs rpc --grant read`
anfs.wim.item.list(state: "draft")           # => [#<data Wim::Item::ListResult id="...", state="draft", ...>, ...]
anfs.wim.item.show(ref: "anfs-x").title      # a result is typed: its fields are the schema's
anfs.pmm.image.list
anfs.ppm.package.install(package_spec: "stack/ruby", yes: true) { |out| puts out.line }   # a streaming call

Anfs.client(socket: true, grant: "write")                           # this machine's socket
Anfs.client(url: "tcp://127.0.0.1:47100", token_file: "~/.local/state/anfs/rpc/token.read")
Anfs.client(exec: true, grant: "write", timeout: 30)                # a pipe to the installed anfs
anfs.call("wim.item.list", state: "draft")                               # any method, by name
```

Each tool is a class (`Anfs::SDK::Tools::Dsm`), each command group a class in it
(`Tools::Pmm::Image`), each command a method whose keywords are its params; its docs are the
command's help. A method raises the error its response carries, by code: `Refused` (a write under
the read grant), `NeedsTerminal` (77: `command` is what a person runs), `CallFailed` (exit N,
with `exit_code` and `command`), `Stale` (75: what it was to change is no longer the version
read, `--if`), `NotFound` (66: what was asked for is not there), `NoStore` (68: the store it is
looked for in is not there), `MethodNotFound`, `InvalidParams`, `Unauthorized`, ...; a
`ConnectionError` (and `Timeout`) when the API is not reached or does not respond. A field error
(a value the command refused, by its field: core's `cli_field_err`) has `field` and
`field_code` (`invalid`, `required`, `taken`, ...), its message the tool's own.

**A socket is one connection, kept** (anfs-rgori): the token line once, then every request, and
several in flight at once from any thread (anfsd answers them concurrently, in the order they
finish). A client is safe to share between threads. A connection that drops fails what was in
flight with a `ConnectionError`; the next call connects again, as it does after 30 s idle or a
fork. `client.close` ends it.

**Results are typed.** A method whose result the schema declares (a list's columns, a detail's
keys: `result` in `rpc.discover`) returns a frozen `Data` of those fields, one class per method
(`Tools::Wim::Item::ListResult`; a list is an Array of them), built with keywords, `to_h` (symbol keys,
nested results as Hashes), `with`. A nested object, or a list of them, is a result too
(`Tools::Wim::Item::ShowResult::BacklinksItem`); numbers, booleans and null are as the schema types
them. A field the result lacks is `nil` (an array: `[]`; `columns:` on a list leaves the others
`nil`), and a field the schema does not know is left out: a new field in a result is compatible
(the policy). `ListResult.from(hash)` builds one from a Hash. A method whose `result` is open
(a path, a log, `rpc.discover`) returns the JSON as it is, and an action its messages: an Array
of Hashes, or the text it printed. There is no Hash mode beside the typed one: a method is typed
however it is called (`anfs.wim.item.list`, `anfs.call("wim.item.list")`, a `Request`); a method of a tool
the stubs do not cover (another source's) returns the JSON as it is.

**The cache.** A client given one (`Anfs.client(cache: Anfs::SDK::Cache.new)`) has
`client.cached`: the same client whose reads (the read grant's methods) are kept 15 s and served
stale up to 10 min while one thread reads them again, one read for callers asking at once; every
write through the client clears it, as does `client.changed!`. A read again that fails with the
tool's error forgets the value; one that cannot reach the API keeps it served.

```ruby
anfs = Anfs.client(cache: Anfs::SDK::Cache.new)
anfs.cached.wsm.space.show(space: "anfs")     # read once, then kept
anfs.wim.item.update(id: "anfs-x", assignment: ["state=done"])   # clears it
```

A request can be built without sending it, and a client can be given its own transport:

```ruby
request = anfs.request { it.wim.item.update(id: "anfs-x", assignment: ["state=done"]) }   # an Anfs::SDK::Request, not sent
request.method, request.params, request.words                          # "wim.item.update", {"id" => ...}, [...]
anfs.call(request)                                                     # sent
Anfs::SDK.request("tool.group.verb", id: "x")                          # one by name; no client needed

Anfs.client(transport: my_transport)     # anything with request(request, timeout:) { |notification| }, url, close
```

The transport interface is in `lib/anfs/sdk/transport.rb`. For tests, `require "anfs/sdk/fake"`:
`Anfs::SDK::Transport::Fake` responds in process from a table or a block, by method and params,
and records what it was asked:

```ruby
Fake = Anfs::SDK::Transport::Fake
fake = Fake.new("pmm.machine.list" => [], ["psm.skill.show", { "skill" => "stack/hi" }] => { ... },   # a Hash typed as the wire's is
                "wim.item.list" => [Anfs::SDK::Tools::Wim::Item::ListResult.from(id: "anfs-x")],  # or the result itself
                "ppm.package.remove" => Fake.error("refused", code: -32_002),
                "pmm.machine.up" => Fake.streaming(["booting"], error: Fake.failed("no image", exit: 2)))
fake = Fake.new { |method, params, streaming| ... }
anfs = Anfs.client(transport: fake)
fake.asked                               # [Fake::Asked(method:, params:, streaming:), ...]
```

The stubs cover core's tools. A tool another source opens to the API (`meta: {rpc: true}`) is
reached with `call`.

## Stability

Each generated method's docs say whether it is `stable` or `experimental` (the policy:
[the repo's README](https://github.com/anfs-io/sdk/blob/main/README.md#stability-and-compatibility)).

## Versions

The SDK is released with anfs, at anfs's version (0.51.0-dev.7 is gem version 0.51.0.dev.7).

Before its first call a client checks the anfs it reached (once per client): `anfs.version.show`'s
`version`, which is `rpc.discover`'s `info.version`, must have the MAJOR.MINOR of the schema the
SDK was generated from (`Anfs::SDK::SCHEMA_VERSION`); a pre-release (`0.51.0-dev.3`) is compared
on its base (`0.51.0`). Otherwise every call raises `Anfs::SDK::Incompatible`: "anfs-sdk 0.51.0
needs anfs 0.51.x; this anfs is 0.50.0". `Anfs.client(version_check: false)`, or
`ANFS_SDK_VERSION_CHECK=0` in the environment, skips it, for development against another line.
`Transport::Fake` says the SDK's own version without a request (`version: "0.50.0"` for another;
`version: nil` makes the check an `anfs.version.show` request like any other).
