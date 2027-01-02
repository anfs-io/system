# dsm's schemas composed into the types a store's records are of (schema/catalog.sh; beret,
# 1z8u88k7lm). Input: the store's resolved schemas, dependency order (what a schema depends on
# first), each {address, dir, manifest (schema.yml), schema (schema.json)}. Output: {types:
# {<type>: <type>}, kind: {<kind>: <address>}, type_of: {<address>: <type>}, problems: [...]},
# each type what the reflection library reads (schema/reflect.sh): its name, title, version,
# description, kinds, default_kind, states, default_state, categories, lifecycles, tags,
# capabilities, required, fields and schema (the fields of every schema of it, merged).
#
# A type is a schema whose depends: is the record alone (anfs/item, anfs/document); a schema's
# type is its first dependency's. A field a schema declares is its kinds' (x-anfs-kinds, else the
# schema's kinds; the record's and a type's own, every kind's): declared again by a schema built
# on it ({} at least), its kinds are added. A schema's required: are required on its kinds
# (x-anfs-required), a type's and the record's on every kind (required).
def uniq: reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end);
def capmerge($a; $b):
  reduce ($b | to_entries[]) as $e ($a;
    .[$e.key] as $v
    | .[$e.key] = (if $v == null then $e.value
        elif ($v | type) == "array" and ($e.value | type) == "array" then ($v + $e.value | uniq)
        elif ($v | type) == "object" and ($e.value | type) == "object" then capmerge($v; $e.value)
        else $v end));
. as $all
| (reduce $all[] as $s ({}; . + {($s.address): $s})) as $by
# each schema's type: itself when it depends on the record alone, else its first dependency's
| (reduce $all[] as $s ({};
    ($s.manifest.depends // []) as $d
    | if $s.address == "anfs/record" or ($d | length) == 0 then .
      elif $d == ["anfs/record"] then . + {($s.address): $s.manifest.name}
      else (.[$d[0]] // null) as $t | if $t == null then . else . + {($s.address): $t} end end)) as $tof
| [$all[] | .address as $a | select($tof[$a] == null and $a != "anfs/record")
    | "\($a): built on no type (its depends: reach neither anfs/item nor anfs/document)"] as $p0
# a kind in two schemas
| [$all[] | .address as $a | (.manifest.kinds // [])[] | {k: ., a: $a}] | group_by(.k)
  | map(select(length > 1) | "kind \(.[0].k): declared by \(map(.a) | join(" and ")): a kind is one schema's") as $p1
| ([$all[] | .address as $a | (.manifest.kinds // [])[] | {(.): $a}] | add // {}) as $kind
| ([$tof | to_entries[] | .value] | uniq) as $types
| {kind: $kind, type_of: $tof, problems: ($p0 + $p1),
   types: ([$types[] | . as $t
     | [$all[] | select($tof[.address] == $t)] as $mem
     | ($mem[0]) as $root
     | [$all[] | select($tof[.address] == null)] as $base
     | ($mem | map(.manifest.kinds // []) | add // [] | uniq) as $kinds
     # the fields, merged down the schemas: the base's and the root's every kind's unless they say
     | (reduce (($base | map(. + {all: true})) + [$root + {all: true}] + $mem[1:] | .[]) as $s ({p: {}, k: {}, r: {}};
         ($s.manifest.kinds // []) as $sk
         | reduce (($s.schema.properties // {}) | to_entries[]) as $e (.;
             ($e.value["x-anfs-kinds"]) as $ek
             | .p[$e.key] = ((.p[$e.key] // {}) * ($e.value | del(.["x-anfs-kinds"], .["x-anfs-required"])))
             | .k[$e.key] = (if .k[$e.key] == "all" then "all"
                 elif $ek == null and $s.all then "all"
                 else ((.k[$e.key] // []) + ($ek // $sk) | uniq) end)
             | .r[$e.key] = ((.r[$e.key] // []) + ($e.value["x-anfs-required"] // []) | uniq))
         | if $s.all then . else reduce (($s.schema.required // [])[]) as $f (.; .r[$f] = ((.r[$f] // []) + $sk | uniq)) end)) as $f
     | ([$f.p | to_entries[] | .key as $k
         | {key: $k, value: (.value
             + (if $f.k[$k] == "all" or $f.k[$k] == null then {} else {"x-anfs-kinds": $f.k[$k]} end)
             + (if ($f.r[$k] // []) == [] then {} else {"x-anfs-required": $f.r[$k]} end))}] | from_entries) as $props
     | (($base + [$root]) | map(.schema.required // []) | add | uniq) as $req
     | ($base + $mem | map(.schema["$defs"] // {}) | add) as $defs
     | ($mem | map(.schema["x-anfs-summary"] // {}) | add) as $summ
     | ($root.schema | del(.allOf, .properties, .required, .["$defs"], .["x-anfs-summary"])
         + {properties: $props, required: $req}
         + (if ($defs | length) > 0 then {"$defs": $defs} else {} end)
         + (if ($summ | length) > 0 then {"x-anfs-summary": $summ} else {} end)) as $schema
     | {key: $t, value: {
         name: $t, title: ($root.schema.title // ""), version: ($root.manifest.version // ""),
         description: (($root.manifest.description // "") | sub("\\s+$"; "") | gsub("\n"; " ")),
         kinds: $kinds, default_kind: ($root.manifest.default_kind // ""),
         states: ($root.manifest.states // []), default_state: ($root.manifest.default_state // ""),
         categories: ($root.manifest.categories // []),
         lifecycles: ($mem | map(.manifest.lifecycles // {}) | add),
         tags: ($mem | map(.manifest.tags // []) | add | uniq),
         capabilities: (reduce ($mem[] | .manifest.capabilities // {}) as $c ({}; capmerge(.; $c))),
         required: $req, fields: ($props | keys_unsorted), schema: $schema,
         schemas: ($mem | map(.address))}}] | from_entries)}
