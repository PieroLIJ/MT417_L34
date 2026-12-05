# Sube un archivo a la microSD del ESP32 por el cable USB.
# Uso (PowerShell, con el monitor serie CERRADO):  .\subir_sd.ps1 COM5 mp3_sd\a128.mp3
param([string]$Puerto, [string]$Archivo)
$bytes = [System.IO.File]::ReadAllBytes((Resolve-Path $Archivo))
$nombre = [System.IO.Path]::GetFileName($Archivo)
$sp = New-Object System.IO.Ports.SerialPort $Puerto, 921600, 'None', 8, 'One'
$sp.ReadTimeout = 8000; $sp.Open(); $sp.DiscardInBuffer()
$sp.Write("`n"); Start-Sleep -Milliseconds 300; $sp.DiscardInBuffer()
$sp.Write("RX $nombre $($bytes.Length)`n")
$resp = ""; $t0 = Get-Date
while (-not $resp.Contains("RXOK")) {
    if ($resp.Contains("RXERR") -or ((Get-Date) - $t0).TotalSeconds -gt 10) { Write-Host "Error: $resp"; $sp.Close(); exit 1 }
    Start-Sleep -Milliseconds 50; $resp += $sp.ReadExisting()
}
$pos = 0
while ($pos -lt $bytes.Length) {
    $n = [Math]::Min(4096, $bytes.Length - $pos)
    $sp.Write($bytes, $pos, $n)
    if ($sp.ReadByte() -ne 75) { Write-Host "Error: respuesta inesperada"; $sp.Close(); exit 1 }
    $pos += $n
    Write-Progress -Activity "Subiendo $nombre" -PercentComplete (100 * $pos / $bytes.Length)
}
Start-Sleep -Milliseconds 300; Write-Host $sp.ReadExisting(); $sp.Close()
Write-Host "Listo: $nombre ($($bytes.Length) bytes)"
