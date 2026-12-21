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

## Versions

The SDK is released with anfs, at anfs's version (0.51.0-dev.1 is gem version 0.51.0.dev.1).
