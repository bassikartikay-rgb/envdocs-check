# envdocs-check

Catch environment variables your code uses but `.env.example` never mentions, before a teammate hits them.

```text
src/db.js:4  DATABASE_URL is used but not documented in .env.example
Checked 12 file(s): 1 undocumented, 0 unused.
```

Works with JavaScript/TypeScript (including Vue, Svelte and Astro), Python, Ruby, Go, PHP and Rust. No dependencies.

## Use it in GitHub Actions

```yaml
name: envdocs
on: [push, pull_request]
jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: bassikartikay-rgb/envdocs-check@main
```

Problems show up as annotations on the pull request.

| Input | Default | Meaning |
| --- | --- | --- |
| `path` | `.` | Folder to scan |
| `example` | `.env.example` | Example file, relative to `path` |
| `ignore` | empty | Comma-separated names to ignore, such as `DEBUG,AWS_*` |
| `fail-on-unused` | `false` | Also fail on documented variables that are never used |

## Run it locally

Needs Windows PowerShell 5.1 or [PowerShell 7](https://github.com/PowerShell/PowerShell) (Windows, macOS, Linux).

```powershell
powershell -ExecutionPolicy Bypass -File check-env.ps1 -Path C:\code\my-app
```

With PowerShell 7, use `pwsh` in place of `powershell`. Exit codes: `0` OK, `1` problems found, `2` bad configuration.

## Good to know

- A commented entry such as `# DEBUG=1` counts as documented, which suits optional variables.
- `NODE_ENV`, `CI`, `HOME`, `PATH` and `PWD` are always ignored.
- Folders such as `node_modules`, `vendor`, `dist` and `build` are skipped.
- It matches text patterns, so names in comments are reported, while computed names (`process.env[key]`) and destructuring (`const { KEY } = process.env`) are not detected.

## Contributing

Issues and pull requests are welcome. Adding a language usually takes one line in `check-env.ps1` and one test. Run the tests with `./tests/run-tests.ps1`.

## License

[MIT](LICENSE)