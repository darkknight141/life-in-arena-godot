param([int]$Port = 8766, [string]$Root = "C:\Users\sasha\life-in-arena-godot\build\web")
$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $Port)
$listener.Start()
$types = @{
  ".html" = "text/html; charset=utf-8"; ".js" = "application/javascript; charset=utf-8";
  ".css" = "text/css; charset=utf-8"; ".png" = "image/png"; ".svg" = "image/svg+xml";
  ".wasm" = "application/wasm"; ".pck" = "application/octet-stream"; ".json" = "application/json";
  ".ico" = "image/x-icon"
}
while ($true) {
  $client = $listener.AcceptTcpClient()
  try {
    $stream = $client.GetStream()
    $reader = New-Object System.IO.StreamReader($stream)
    $line = $reader.ReadLine()
    while (($h = $reader.ReadLine()) -ne $null -and $h -ne "") { }
    $path = "/"
    if ($line -match '^[A-Z]+\s+(\S+)') { $path = $Matches[1] }
    $path = $path.Split('?')[0].TrimStart('/')
    if ($path -eq "") { $path = "index.html" }
    $file = Join-Path $Root $path
    if (Test-Path $file -PathType Leaf) {
      $bytes = [System.IO.File]::ReadAllBytes($file)
      $ext = [System.IO.Path]::GetExtension($file).ToLower()
      $ct = $types[$ext]; if (-not $ct) { $ct = "application/octet-stream" }
      $head = "HTTP/1.1 200 OK`r`nContent-Type: $ct`r`nContent-Length: $($bytes.Length)`r`nCache-Control: no-store`r`nConnection: close`r`n`r`n"
      $hb = [System.Text.Encoding]::ASCII.GetBytes($head)
      $stream.Write($hb, 0, $hb.Length)
      $stream.Write($bytes, 0, $bytes.Length)
    } else {
      $hb = [System.Text.Encoding]::ASCII.GetBytes("HTTP/1.1 404 Not Found`r`nContent-Length: 0`r`nConnection: close`r`n`r`n")
      $stream.Write($hb, 0, $hb.Length)
    }
    $stream.Flush()
  } catch { } finally { $client.Close() }
}
