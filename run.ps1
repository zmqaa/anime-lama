param(
    [Parameter(Mandatory = $true, Position = 0)][string]$Image,
    [Parameter(Mandatory = $true, Position = 1)][string]$Mask,
    [Parameter(Mandatory = $true, Position = 2)][string]$Output
)

$ErrorActionPreference = 'Stop'
$Python = Join-Path $PSScriptRoot '.venv\Scripts\python.exe'
if (!(Test-Path -LiteralPath $Python)) {
    throw "Project Python is missing. Follow the environment setup in README.md."
}
& $Python -X utf8 (Join-Path $PSScriptRoot 'inpaint.py') $Image $Mask $Output
exit $LASTEXITCODE
