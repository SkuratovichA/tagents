## Why

The plugin validator (`claude plugin validate --strict`) refuses a plugin that keeps files in its `bin/` folder, because claude.ai does not accept one, and CI fails on it. The launcher of the `knowledge` server is started by path from the manifest, so the folder being called `bin` carries nothing.

## What Changes

- The launcher moves from `plugins/okb/bin/okb-mcp` to `plugins/okb/scripts/okb-mcp`; its behaviour and its messages do not change.
- The manifest argument, the shipped list of the generator, the tests and the workflow path filters name the new path.

## Impact

- Specs: `claude-code-plugin` (the manifest, the launcher, the location, the marketplace entry), `plugin-contract` (the two-plugin generator scenario).
- An installed `okb` plugin gets the new path with the next plugin update; the manifest and the file move together.
