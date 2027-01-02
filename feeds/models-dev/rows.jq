# models.dev's api.json to anfs/model rows (the fetch runs it): a value of the wrong type, or
# none, is left out, never null

def num: if type == "number" then . else null end;
def int: if type == "number" and . > 0 then floor else null end;
def str: if type == "string" and length > 0 then . else null end;
def strs: if type == "array" then [.[] | select(type == "string" and length > 0)] else null end;
to_entries[] | .key as $p | (.value.models // {}) | to_entries[] | .value as $m |
{
  provider: $p,
  id: ($m.id // .key),
  name: ($m.name | str),
  family: ($m.family | str),
  context: ($m.limit.context? | int),
  output: ($m.limit.output? | int),
  price_input: ($m.cost.input? | num),
  price_output: ($m.cost.output? | num),
  price_cache_read: ($m.cost.cache_read? | num),
  price_cache_write: ($m.cost.cache_write? | num),
  reasoning: (if ($m.reasoning | type) == "boolean" then $m.reasoning else null end),
  efforts: ([($m.reasoning_options // [])[]? | select(.type? == "effort") | .values[]?] | strs | if length > 0 then . else null end),
  modalities_in: ($m.modalities.input? | strs),
  modalities_out: ($m.modalities.output? | strs),
  knowledge: ($m.knowledge | str),
  release_date: ($m.release_date | str),
  last_updated: ($m.last_updated | str),
  status: ($m.status | str),
  open_weights: (if ($m.open_weights | type) == "boolean" then $m.open_weights else null end)
} | with_entries(select(.value != null))
