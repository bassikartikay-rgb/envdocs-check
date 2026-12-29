# Dependency-free tests. Run: ./tests/run-tests.ps1
$ErrorActionPreference = 'Stop'
$script = Join-Path (Split-Path $PSScriptRoot -Parent) 'check-env.ps1'
$shell = (Get-Process -Id $PID).Path
$temp = Join-Path ([IO.Path]::GetTempPath()) ('envdocs-' + [guid]::NewGuid())
$script:failed = 0
$script:count = 0
$savedActions = $env:GITHUB_ACTIONS
$env:GITHUB_ACTIONS = ''

function Test-Case([string]$Name, [hashtable]$Files, [int]$ExitCode, [string[]]$Contains = @(), [string[]]$Excludes = @(), [string[]]$Options = @()) {
    $script:count++
    $dir = Join-Path $temp $script:count
    foreach ($key in $Files.Keys) {
        $target = Join-Path $dir $key
        [void](New-Item -ItemType Directory -Force (Split-Path $target -Parent))
        [IO.File]::WriteAllText($target, $Files[$key])
    }
    $output = (& $shell -NoProfile -ExecutionPolicy Bypass -File $script -Path $dir @Options) -join "`n"
    $actual = $LASTEXITCODE
    $problems = @()
    if ($actual -ne $ExitCode) { $problems += "exit code $actual, expected $ExitCode" }
    foreach ($text in $Contains) { if (-not $output.Contains($text)) { $problems += "missing '$text'" } }
    foreach ($text in $Excludes) { if ($output.Contains($text)) { $problems += "unexpected '$text'" } }
    if ($problems) {
        $script:failed++
        Write-Output "FAIL $Name - $($problems -join '; ')`n$output"
    }
    else { Write-Output "ok   $Name" }
}

try {
    Test-Case 'documented variable passes' @{ '.env.example' = 'API_KEY='; 'a.js' = 'process.env.API_KEY' } 0
    Test-Case 'missing variable reports its line' @{ '.env.example' = ''; 'a.ts' = "`n`nprocess.env.API_KEY" } 1 @('a.ts:3', 'API_KEY is used')
    Test-Case 'JavaScript forms' @{ '.env.example' = ''; 'a.js' = "process.env['A1']; process.env?.A2; import.meta.env.VITE_A3; import.meta.env.MODE" } 1 @('A1 is', 'A2 is', 'VITE_A3 is', '3 undocumented')
    Test-Case 'Python forms' @{ '.env.example' = ''; 'a.py' = "os.environ['P1']; os.environ.get(""P2""); os.getenv('P3', 'x')" } 1 @('P1 is', 'P2 is', 'P3 is')
    Test-Case 'Ruby, Go, PHP and Rust forms' @{
        '.env.example' = ''; 'a.rb' = "ENV['R1']; ENV.fetch('R2')"; 'a.go' = 'os.Getenv("G1"); os.LookupEnv("G2")'
        'a.php' = "getenv('H1'); `$_ENV['H2']; env('H3')"; 'a.rs' = 'env::var("S1"); env!("S2")'
    } 1 @('R1 is', 'R2 is', 'G1 is', 'G2 is', 'H1 is', 'H2 is', 'H3 is', 'S1 is', 'S2 is', '9 undocumented')
    Test-Case 'names are case-sensitive' @{ '.env.example' = 'api_key='; 'a.js' = 'process.env.API_KEY' } 1
    Test-Case 'commented and exported entries count' @{ '.env.example' = "# OPT=1`nexport TOKEN=x"; 'a.js' = 'process.env.OPT + process.env.TOKEN' } 0
    Test-Case 'dependency folders are skipped' @{ '.env.example' = ''; 'node_modules/x/a.js' = 'process.env.NOPE' } 0 @('Checked 0')
    Test-Case 'nested folders are scanned' @{ '.env.example' = ''; 'src/deep/a.js' = 'process.env.DEEP' } 1 @('src/deep/a.js:1')
    Test-Case 'ignore supports wildcards' @{ '.env.example' = ''; 'a.js' = 'process.env.AWS_REGION; process.env.DEBUG' } 0 -Options '-Ignore', 'AWS_*,DEBUG'
    Test-Case 'unused is allowed by default' @{ '.env.example' = 'OLD=1' } 0
    Test-Case 'unused can fail' @{ '.env.example' = "`nOLD=1" } 1 @('.env.example:2', 'OLD is documented but never used') -Options '-FailOnUnused'
    Test-Case 'missing example is a configuration error' @{ 'a.js' = '' } 2 @('example file not found')
    $env:GITHUB_ACTIONS = 'true'
    Test-Case 'GitHub annotations are emitted' @{ '.env.example' = ''; 'a.js' = 'process.env.KEY' } 1 @('::error file=', ',line=1::KEY is used')
}
finally {
    $env:GITHUB_ACTIONS = $savedActions
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}

Write-Output "$($script:count - $script:failed)/$($script:count) passed"
if ($script:failed) { exit 1 }
exit 0
