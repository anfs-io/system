# Feeds

Public lists fetched into one database on this machine, a table each (core AGENTS.md, "Feeds";
`anfs feed -h`). Each is `feeds/<name>/`: its `feed.yml` (name, version, description, `schema:`
the schema its rows follow) and an executable `fetch` that prints one JSON object per row, or
exits 3 when nothing changed (`distro/lib/anfs/feed-fetch.sh` says what it is given).

| Feed | What | Schema |
| --- | --- | --- |
| `models-dev` | every model [models.dev](https://models.dev) lists (MIT, no key): limits, prices, efforts | `anfs/model` |
| `huggingface-mlx` | the Hugging Face Hub's models for the MLX library, page by page | `anfs/huggingface-model` |

`anfs feed refresh` loads them (the routine `anfs/feeds`, daily); `anfs feed create <name> --schema
<org>/<name> --source <source>` starts one of your own.
