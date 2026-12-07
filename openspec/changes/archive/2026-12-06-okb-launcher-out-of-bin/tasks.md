## 1. Move the launcher

- [x] 1.1 `plugins/okb/bin/okb-mcp` becomes `plugins/okb/scripts/okb-mcp` and the folder `bin` is gone
- [x] 1.2 The manifest, the generator's shipped list, the tests, the workflow filters and the guide name the new path (`pnpm plugin:check`, `pnpm --filter ./packages/contract test`, `bash tests/knowledge-launcher.sh`)
- [x] 1.3 `claude plugin validate plugins/okb --strict` exits 0
