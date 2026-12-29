<#
.SYNOPSIS
Finds environment variables your code reads but .env.example does not mention.
.DESCRIPTION
Exit codes: 0 = OK, 1 = problems found, 2 = bad configuration.
.EXAMPLE
./check-env.ps1 -Path . -Example .env.example -Ignore 'DEBUG,AWS_*'
#>
param(
    [string]$Path = '.',
    [string]$Example = '.env.example',
    [string]$Ignore = '',
    [switch]$FailOnUnused
)

$ErrorActionPreference = 'Stop'

$name = '([A-Za-z_][A-Za-z0-9_]*)'
$quoted = "\s*['""``]$name['""``]"
$js = @(
    "\bprocess\.env(?:\?)?\.$name"
    "\bprocess\.env(?:\?\.)?\[$quoted\s*\]"
    "\bimport\.meta\.env\.(?!(?:MODE|DEV|PROD|SSR|BASE_URL)\b)$name"
)
$py = @("\bos\.environ\[$quoted\s*\]", "\bos\.environ\.get\($quoted", "\bos\.getenv\($quoted")
$patterns = @{
    '.py'  = $py
    '.rb'  = @("\bENV\[$quoted\s*\]", "\bENV\.fetch\($quoted")
    '.go'  = @("\bos\.(?:Getenv|LookupEnv)\($quoted")
    '.php' = @("\bgetenv\($quoted", "\`$_ENV\[$quoted\s*\]", "\benv\($quoted")
    '.rs'  = @("\benv::var(?:_os)?\($quoted", "\b(?:option_)?env!\($quoted")
}
foreach ($ext in '.js', '.jsx', '.ts', '.tsx', '.mjs', '.cjs', '.mts', '.cts', '.vue', '.svelte', '.astro') {
    $patterns[$ext] = $js
}

$skipDirs = 'node_modules', '.git', 'vendor', 'dist', 'build', 'target', 'coverage', '.venv', 'venv', '.next', '.nuxt', '__pycache__'
$ignored = @('NODE_ENV', 'CI', 'HOME', 'PATH', 'PWD') + @($Ignore -split '[,\s]+' | Where-Object { $_ })

function Test-Ignored([string]$Variable) {
    foreach ($pattern in $ignored) { if ($Variable -clike $pattern) { return $true } }
    return $false
}

function Get-SourceFile([string]$Directory) {
    foreach ($item in Get-ChildItem -LiteralPath $Directory -Force | Sort-Object Name) {
        if ($item.PSIsContainer) {
            $isLink = $item.Attributes -band [IO.FileAttributes]::ReparsePoint
            if (-not $isLink -and $skipDirs -notcontains $item.Name) { Get-SourceFile $item.FullName }
        }
        elseif ($patterns.ContainsKey($item.Extension)) { $item.FullName }
    }
}

function Get-DisplayPath([string]$FullName) {
    $base = (Get-Location).ProviderPath.TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
    if ($FullName.StartsWith($base)) { $FullName = $FullName.Substring($base.Length) }
    return $FullName.Replace('\', '/')
}

function Write-Problem([string]$Message, [string]$File, [int]$Line) {
    Write-Output "${File}:${Line}  $Message"
    if ($env:GITHUB_ACTIONS -eq 'true') {
        $safe = $File.Replace('%', '%25').Replace(':', '%3A').Replace(',', '%2C')
        Write-Output "::error file=$safe,line=$Line::$Message"
    }
}

if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
    Write-Output "Error: folder not found: $Path"
    exit 2
}
$root = (Resolve-Path -LiteralPath $Path).ProviderPath
$examplePath = if ([IO.Path]::IsPathRooted($Example)) { $Example } else { Join-Path $root $Example }
if (-not (Test-Path -LiteralPath $examplePath -PathType Leaf)) {
    Write-Output "Error: example file not found: $examplePath"
    exit 2
}

# Ordinal dictionaries: environment variable names are case-sensitive.
$documented = New-Object 'System.Collections.Generic.Dictionary[string,int]' ([StringComparer]::Ordinal)
$optional = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
$lineNumber = 0
foreach ($line in [IO.File]::ReadAllLines($examplePath)) {
    $lineNumber++
    $match = [regex]::Match($line, "^\s*(#?)\s*(?:export\s+)?$name\s*=")
    if (-not $match.Success) { continue }
    if ($match.Groups[1].Value) { [void]$optional.Add($match.Groups[2].Value) }
    else { $documented[$match.Groups[2].Value] = $lineNumber }
}

$used = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
$missing = 0
$fileCount = 0
foreach ($file in Get-SourceFile $root) {
    $fileCount++
    $text = [IO.File]::ReadAllText($file)
    foreach ($pattern in $patterns[[IO.Path]::GetExtension($file)]) {
        foreach ($match in [regex]::Matches($text, $pattern)) {
            $variable = $match.Groups[1].Value
            $isNew = $used.Add($variable)
            if (-not $isNew -or $documented.ContainsKey($variable) -or $optional.Contains($variable) -or (Test-Ignored $variable)) { continue }
            $missing++
            $lineNumber = $text.Substring(0, $match.Groups[1].Index).Split("`n").Count
            Write-Problem "$variable is used but not documented in $Example" (Get-DisplayPath $file) $lineNumber
        }
    }
}

$unused = 0
if ($FailOnUnused) {
    foreach ($variable in $documented.Keys) {
        if ($used.Contains($variable) -or (Test-Ignored $variable)) { continue }
        $unused++
        Write-Problem "$variable is documented but never used" (Get-DisplayPath $examplePath) $documented[$variable]
    }
}

Write-Output "Checked $fileCount file(s): $missing undocumented, $unused unused."
if ($missing + $unused -gt 0) { exit 1 }
exit 0
