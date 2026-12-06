## MODIFIED Requirements

### Requirement: The generator knows two plugins
The generator SHALL keep, for each of `tagents` and `okb`, its manifest, generated files, shipped files, digest and version, and `pnpm plugin:check` SHALL fail when either is stale. `contract.json` SHALL list the tools of the `okb` plugin's server `knowledge` and of the `tagents` server separately.

#### Scenario: Only okb's launcher changes
- **WHEN** only `plugins/okb/scripts/okb-mcp` changes
- **THEN** the digest and version of `okb` move and those of `tagents` do not (`pnpm -r test`)
