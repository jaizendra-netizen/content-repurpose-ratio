# content-repurpose-ratio

Lua command line tool and library. You give it a CSV of content assets and, for each one, the asset it was derived from (empty for an original), and it counts how much was made from each original. The repurpose ratio is derived pieces divided by originals, shown with 2 decimals (n/a when there are no originals). For each original it reports the direct children, all descendants (children of children are counted too) and the longest chain, which is the number of derivation steps from the original down to its deepest descendant. Originals are sorted by descendants, highest first, then by asset_id. It lists the originals with no children as not repurposed, with their share of all originals to 1 decimal, and counts the derived pieces per kind with their share to 1 decimal. It only reads your list: it says nothing about the quality or the reach of any piece.

Part of the [OneGTMLab](https://www.onegtmlab.dev) free GTM tools. Background on the idea: [Claude Code for marketing](https://www.onegtmlab.dev/growth-playbooks/claude-code-for-marketing).

## Install

```
luarocks install content-repurpose-ratio
```

## Use

CSV columns: asset_id (unique), kind (any label such as article, post or video; letter case is ignored and the first spelling seen is shown; an empty kind is shown as "(no kind)"), derived_from (the asset_id of the parent asset, empty for an original). The tool stops with an error naming the row and exit code 1 when derived_from names an asset that is not in the file, when an asset derives from itself, when assets derive from each other in a loop (the loop is printed as a path), when an asset_id is repeated, when asset_id is empty, when a column is missing, when the file is missing, or when the file has no rows.

```
$ lua bin/content-repurpose-ratio sample.csv
assets: 9
originals: 3
derived pieces: 6
repurpose ratio: 2.00 (derived pieces / originals)
per original (most descendants first):
  a1 (Article): direct children 3, all descendants 5, longest chain 2
  a2 (video): direct children 1, all descendants 1, longest chain 1
  a3 (Article): direct children 0, all descendants 0, longest chain 0
not repurposed: a3 (1 of 3 originals, 33.3%)
derived pieces by kind:
  post: 3 (50.0%)
  clip: 1 (16.7%)
  quote: 1 (16.7%)
  video: 1 (16.7%)
```

## Test

```
lua tests/run.lua
```

Offline, no network calls, no dependencies beyond the language runtime. MIT licensed.
