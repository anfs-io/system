# anfs SDKs

Clients of anfs's toolkit API (`anfs rpc`: JSON-RPC 2.0, a request per line), so a program
uses anfs's tools as methods rather than the wire. One schema, exported from anfs itself
(`rpc.discover`, an OpenRPC document); one generator; a hand-written runtime per language.

| Directory | What |
| --- | --- |
| `schema/anfs.openrpc.json` | the API's methods as the installed anfs serves them (`bin/export-schema`) |
| `generator/` | the generator and its ERB templates, one directory per language (`bin/generate`) |
| `ruby/` | the gem `anfs-sdk` |

Python and TypeScript come later, from the same schema and generator.

## Ruby

```ruby
require "anfs/sdk"

anfs = Anfs.client                      # ANFS_RPC_URL/ANFS_RPC_TOKEN, else a pipe to `anfs rpc --grant read`
anfs.dsm.list(state: "draft")           # => [{"id" => "...", "state" => "draft", ...}, ...]
anfs.pmm.image.list
anfs.ppm.install(package_spec: "stack/ruby", yes: true) { |out| puts out.line }   # a stream

Anfs.client(listener: true, grant: "write")                         # this host's listener
Anfs.client(url: "tcp://127.0.0.1:47100", token_file: "~/.local/state/anfs/rpc/token.read")
Anfs.client(exec: true, grant: "write", timeout: 30)                # a pipe to the installed anfs
anfs.call("dsm.list", state: "draft")                               # any method, by name
```

Each tool is a class (`Anfs::SDK::Tools::Dsm`), each command group a class in it
(`Tools::Pmm::Image`), each command a method whose keywords are its params; its docs are the
command's help. A method raises the error its answer carries, by code: `Refused` (a write under
the read grant), `NeedsTerminal` (77: `command` is what a person runs), `RunFailed` (exit N,
with `exit_code` and `command`), `MethodNotFound`, `InvalidParams`, `Unauthorized`, ...; a
`ConnectionError` (and `Timeout`) when the API is not reached or does not answer.

A request can be built without sending it, and a client can be given its own transport:

```ruby
request = anfs.request { it.dsm.state(id: "anfs-x", state: "done") }   # an Anfs::SDK::Request, not sent
request.method, request.params, request.words                          # "dsm.state", {"id" => ...}, [...]
anfs.call(request)                                                     # sent
Anfs::SDK.request("tool.group.verb", id: "x")                          # one by name; no client needed

Anfs.client(transport: my_transport)     # anything with request(request, timeout:) { |note| }, url, close
```

The transport interface is in `lib/anfs/sdk/transport.rb`. For tests, `require "anfs/sdk/fake"`:
`Anfs::SDK::Transport::Fake` answers in process from a table or a block, by method and params,
and records what it was asked:

```ruby
Fake = Anfs::SDK::Transport::Fake
fake = Fake.new("pmm.list" => [], ["psm.show", { "skill" => "stack/hi" }] => { ... },
                "ppm.remove" => Fake.error("refused", code: -32_002),
                "pmm.up" => Fake.stream(["booting"], error: Fake.failed("no image", exit: 2)))
fake = Fake.new { |method, params, stream| ... }
anfs = Anfs.client(transport: fake)
fake.asked                               # [Fake::Asked(method:, params:, stream:), ...]
```

The stubs cover core's tools. A tool another source opens to the API (`meta: {rpc: true}`) is
reached with `call`.

## Stability and compatibility

Every method is `stable` or `experimental`, as anfs says it (`rpc.discover`'s
`x-anfs-stability`; a tool's command declared `cli_cmd --stable` is stable), and each generated
method's docs say which. **Every method is experimental for now**; one is promoted as it
settles.

- **Experimental**: its name, params or result may change, or it may go, in any release,
  without a note.
- **Stable**: before 1.0, it changes incompatibly only with a release note that says what
  changed and what to do. From 1.0, semver: an incompatible change only in a major release.
- Compatible in any release: a new method, a new optional param, a new field in a result.

The policy is anfs's (core AGENTS.md, "The toolkit API"); the version check below is how a
client finds out it reached an anfs of another line.

## Versions

The SDK is released with anfs, at anfs's version (0.51.0-dev.1 is gem version 0.51.0.dev.1).

Before its first call a client checks the anfs it reached (once per client): `anfs.version`'s
`version`, which is `rpc.discover`'s `info.version`, must have the MAJOR.MINOR of the schema the
SDK was generated from (`Anfs::SDK::SCHEMA_VERSION`); a pre-release (`0.51.0-dev.3`) is compared
on its base (`0.51.0`). Otherwise every call raises `Anfs::SDK::Incompatible`: "anfs-sdk 0.51.0
needs anfs 0.51.x; this anfs is 0.50.0". `Anfs.client(version_check: false)`, or
`ANFS_SDK_VERSION_CHECK=0` in the environment, skips it, for development against another line.
`Transport::Fake` says the SDK's own version without a request (`version: "0.50.0"` for another;
`version: nil` makes the check an `anfs.version` request like any other).
