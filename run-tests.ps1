# Runs every regression script in tests/ with the user-installed Python 3.12 (needs the lupa package).
param([string]$Python = "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe")
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$failed = 0
foreach ($t in Get-ChildItem (Join-Path $root 'tests') -Filter 'test_*.py') {
  $out = & $Python -I $t.FullName 2>&1 | Out-String
  if ($LASTEXITCODE -eq 0) {
    Write-Output ("PASS  {0}" -f $t.Name)
  } else {
    $failed++
    Write-Output ("FAIL  {0}" -f $t.Name)
    Write-Output (($out -split "`n" | Where-Object { $_ -match 'Error|error:|assert|line \d+' } | Select-Object -Last 6) -join "`n")
  }
}
Write-Output ("{0} failed" -f $failed)
exit $failed
