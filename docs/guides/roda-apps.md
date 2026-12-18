# Roda apps: conventions

anfs's web apps are [Roda](https://roda.jeremyevans.net) apps with [Phlex](https://www.phlex.fun)
views: the dashboard ([core/ui](../../containers/ui/README.md)), the pages packages add to it as
plugins (chorus's Items pages), and the tenant console to come. This page is how a new route,
page or app is written. Each plugin named here is Roda's own; its page in
[Roda's documentation](https://roda.jeremyevans.net/documentation.html) has the detail.

## Paths: REST, per resource

A resource has an index and a show page. Views of a collection hang off the index. Writes go to
the resource itself, with the HTTP verb that says what they do.

| Request | Path | Is |
| --- | --- | --- |
| `GET` | `/items` | the index: the list |
| `GET` | `/items/board` | another view of the same collection |
| `GET` | `/items/:id` | the show page |
| `PATCH` | `/items/:id` | change it (its state, a field) |
| `POST` | `/items` | make one |
| `DELETE` | `/items/:id` | remove it |
| `GET` | `/units/:unit` | another resource's show page, at its own top level |

- A resource that has a page of its own is a top-level path (`/units/:unit`), not a path under
  another resource (`/items/units/:unit`). Link between them instead.
- A show page shows the resource and what belongs to it. A unit's page holds its description,
  its items and its feature catalog as sections, and links to `/items?unit=<unit>` for the full,
  filterable list.
- Filters and views are query parameters on the index (`/items?state=ready&unit=chorus`): the URL
  is the view, so it can be shared and bookmarked.

## One file per top-level resource: `hash_branches`

```ruby
# app.rb
class App < Roda
  plugin :hash_branches

  Dir[File.join(__dir__, "routes", "*.rb")].each { require it }

  route do |r|
    r.root { ... }
    r.hash_branches
  end
end

# routes/items.rb
class App
  hash_branch("items") do |r|
    r.is { ... }                  # GET /items
    r.get("board") { ... }        # GET /items/board
    r.on(:item_id) do |id|        # /items/:id
      r.get(true) { ... }
      r.patch(true) { ... }
    end
  end
end
```

`r.hash_branches` dispatches on the next path segment in one lookup, however many branches
there are. A branch inside a branch takes a namespace: `hash_branch("/items", "board") { ... }`
and `r.hash_branches` within `hash_branch("items")`.

In anfs-ui, a plugin's `routes { |r| ... }` block already runs under its own prefix
(`/<name>`): treat it as that resource's branch, and give another resource a plugin route of its
own rather than nesting it.

## Ids and names: `symbol_matchers`, `class_matchers`

Define the pattern for an id once, by name, and use the name in every route:

```ruby
plugin :symbol_matchers
symbol_matcher(:item_id, /([a-z]+-[0-9a-z]{4,8})/)   # anfs-7k3q, anfs-6uzof
symbol_matcher(:unit, /([a-z][a-z0-9-]*)/)

r.on(:item_id) { |id| ... }
r.get("units", :unit) { |unit| ... }
```

A route never writes its own regexp for an id. When one pattern is shared, a change to the id's
shape (four characters to five) is one line, and every route takes it.

When a match should become an object, `class_matchers` converts it; a block that returns `nil`
or `false` is no match (a 404):

```ruby
plugin :class_matchers
class_matcher(Item, /([a-z]+-[0-9a-z]{4,8})/) { |id| Item.find(id) }

r.on(Item) { |item| ... }
```

## URLs: the `path` plugin

Build every URL from one definition per resource, never by string interpolation in a view:

```ruby
plugin :path
path(:item) { |id| "/items/#{id}" }       # item_path("anfs-7k3q")
path(:unit) { |unit| "/units/#{unit}" }   # unit_path("chorus")
path(Item) { |item| "/items/#{item.id}" } # path(item)
```

The path and the matcher are the two halves of one route: change them together.

## Views: Phlex components as partials

A page is a Phlex component; a part shared by pages is a component too, and a page embeds it.
A show page that lists what belongs to it renders the same list component the index renders,
given the filtered rows:

```ruby
class Views::Units::Show < Phlex::HTML
  def view_template
    h1 { @unit }
    render Views::Items::List.new(result: @items, filters: @filters, path: "/items")
    render Views::Items::Catalog.new(unit: @unit, result: @features)
  end
end
```

The ui renders a returned component itself (`custom_block_results` with
`handle_block_result(Phlex::SGML, &:call)`), so a route returns the component.

## Input: `typecast_params`

Read parameters through `typecast_params`, typed and checked, not from `r.params` directly:

```ruby
plugin :typecast_params

page = typecast_params.pos_int("page", 1)
state = typecast_params.nonempty_str!("state")    # raises when missing or empty
ids = typecast_params.array!(:nonempty_str, "ids")
```

A missing or malformed required parameter raises `Roda::RodaPlugins::TypecastParams::Error`;
answer it with a 400 in `error_handler`. A value with a closed set of choices (a state, a
priority) is still checked against that set.

## Writes: `all_verbs`, and forms

`plugin :all_verbs` adds `r.patch`, `r.put` and `r.delete`. A write is a `PATCH`, `POST` or
`DELETE` on the resource, never a `GET` and never a separate `/action` path.

An HTML form sends only `GET` and `POST`. A page sends `PATCH` and `DELETE` from script (`fetch`,
Turbo) with the real method. A form that must work without script posts a `_method` field
through `Rack::MethodOverride`; Roda's `route_csrf` documentation warns that method override
weakens CSRF protection, so when it is used, the CSRF check reads the overridden method
(`route_csrf`'s `csrf_request_method`).

In anfs-ui a write runs a tool's command as a job (the Activity page lists it), through the
toolkit API. The route maps the verb on the resource onto that job: `PATCH /items/:id` with
`state=done` runs `chorus state <id> done`. The argv is built from typed, checked parameters,
never from a string.

## CSRF: `route_csrf`

```ruby
plugin :route_csrf

route do |r|
  check_csrf!     # every POST, PATCH, PUT and DELETE
  ...
end
```

A form carries `csrf_tag(path, method)`; script sends the token from `csrf_token(path, method)`.
anfs-ui today checks the `Origin` header on its action requests (same origin only) and runs
actions only for a viewer on the same machine, unless `ANFS_UI_REMOTE_ACTIONS=1`.

## JSON: `type_routing`, `json`

When a resource needs a JSON view as well as a page, serve both from one route:

```ruby
plugin :type_routing      # /items/anfs-7k3q.json, or Accept: application/json
plugin :json

r.on(:item_id) do |id|
  item = load_item(id)
  r.html { Views::Items::Item.new(item:) }
  r.json { item }        # a Hash or an Array is the body, as application/json
end
```

`json_parser` reads a JSON request body into `r.params`; give it
`content_type_regexp: /\Aapplication\/json\b/i`.

## Errors: `error_handler`, `not_found`, `status_handler`

| Plugin | Runs when | Use |
| --- | --- | --- |
| `error_handler` | a route raises | the failure page; record the exception on the trace (below) |
| `not_found` | the response is a 404 with an empty body (no route matched) | the not-found page |
| `status_handler` | the response is any given status with an empty body | `status_handler(403) { ... }`, `status_handler(405) { ... }` |

A 404 raises nothing. A route whose matcher does not match a valid id answers 404 silently, so a
404 on a path the app links to itself is a bug to watch for (telemetry, next).

## Telemetry

Traces go to the telemetry stack with OpenTelemetry's Ruby SDK and its Rack instrumentation,
and are off unless an endpoint is set. See [Signals, events and work](../architecture/signals-events-work.md).

```ruby
# Gemfile
gem "opentelemetry-sdk"
gem "opentelemetry-exporter-otlp"
gem "opentelemetry-instrumentation-rack"
```

```ruby
# config.ru, before run
if ENV["OTEL_EXPORTER_OTLP_ENDPOINT"].to_s != ""
  require "opentelemetry/sdk"
  require "opentelemetry/exporter/otlp"
  require "opentelemetry/instrumentation/rack"
  OpenTelemetry::SDK.configure do |c|
    c.use "OpenTelemetry::Instrumentation::Rack", untraced_endpoints: ["/up", "/stream"]
  end
  use(*OpenTelemetry::Instrumentation::Rack::Instrumentation.instance.middleware_args)
end
```

```ruby
# app.rb: error_handler hides the exception from Rack, so record it on the request's span
plugin :error_handler do |error|
  OpenTelemetry::Trace.current_span.record_exception(error) if defined?(OpenTelemetry::Trace)
  failure_page(error)
end

# the request log, one line per request
plugin :common_logger, Logger.new($stdout), method: :info
```

- `OTEL_SERVICE_NAME` names the app; `OTEL_EXPORTER_OTLP_ENDPOINT` is the collector's OTLP/HTTP
  address (`http://host.containers.internal:4318` from a container to the host's telemetry).
- Leave `/up` (the heartbeat) and `/stream` (server-sent events, a request that never ends) out
  of tracing.
- Traces are stable in OpenTelemetry Ruby; its logs and metrics are still in development. Request
  rates and errors come from the spans, in the collector, not from metrics code in the app.

## Auth

| Need | Use |
| --- | --- |
| accounts of the app's own (login, password reset, two factors) | [Rodauth](https://rodauth.jeremyevans.net): `plugin :rodauth do enable :login, :logout end` and `r.rodauth` in the route |
| single sign-on with an organization's identity provider | OpenID Connect against [authentik](https://github.com/anfs-io/stack/blob/main/containers/authentik/README.md) (stack's `authentik` container), for example through Rodauth's external `rodauth-omniauth` feature |

anfs-ui has no login: it answers only its own host names (`host_authorization`), is published on
`127.0.0.1` unless `ANFS_UI_BIND` says otherwise, and runs actions only for a local viewer.

## Also in every app

| Plugin | For |
| --- | --- |
| `heartbeat` | `/up`, for health checks (`plugin :heartbeat, path: "/up"`) |
| `host_authorization` | answer only the app's own host names (DNS rebinding) |
| `content_security_policy`, `default_headers` | the security headers |
| `public` | the static files |
