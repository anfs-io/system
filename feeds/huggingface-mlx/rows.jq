# A page of the Hub's /api/models (a list of models) to anfs/huggingface-model rows (the fetch runs
# it on each): a value of the wrong type, or none, is left out, never null
def str: if type == "string" and length > 0 then . else null end;
def int: if type == "number" then floor else null end;
def day: if type == "string" and length >= 10 then .[0:10] else null end;
.[]? | select(type == "object" and (.id | type) == "string") |
(if (.tags | type) == "array" then [.tags[] | select(type == "string" and length > 0)] else [] end) as $tags |
{
  provider: "huggingface",
  id: .id,
  name: (.id | split("/") | last),
  author: ((.author | str) // (if (.id | contains("/")) then (.id | split("/") | first) else null end)),
  release_date: (.createdAt | day),
  last_updated: (.lastModified | day),
  open_weights: true,
  modalities_in: (if .pipeline_tag == "text-generation" then ["text"]
    elif .pipeline_tag == "image-text-to-text" then ["text", "image"] else null end),
  modalities_out: (if .pipeline_tag == "text-generation" or .pipeline_tag == "image-text-to-text" then ["text"] else null end),
  downloads: (.downloads | int),
  likes: (.likes | int),
  trending: (if (.trendingScore | type) == "number" then .trendingScore else null end),
  pipeline: (.pipeline_tag | str),
  library: (.library_name | str),
  tags: (if ($tags | length) > 0 then $tags else null end),
  base_model: ([$tags[] | select(startswith("base_model:")) | ltrimstr("base_model:") | select(contains(":") | not)] | first),
  quantization: ([$tags[] | select(test("^[0-9]+(\\.[0-9]+)?-?bit$"))] | first),
  gated: (if (.gated | type) == "boolean" then .gated elif (.gated | type) == "string" then true else null end)
} | with_entries(select(.value != null))
