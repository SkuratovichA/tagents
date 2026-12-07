## 1. The mode

- [x] 1.1 `tagents setup --plugins [--check]` reads the marketplace and the versions from the checkout and updates only the entries that are behind. Proof: `tests/setup.sh` section 18.
- [x] 1.2 The installer runs it on every run that installs and reports a failure last. Proof: `tests/install.sh` section 18.
- [x] 1.3 The help text, the guides, the readme and the changelog. Proof: `pnpm plugin:check`, `pnpm spec:check`.
