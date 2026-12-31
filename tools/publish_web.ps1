param(
  [string]$Src = "C:\Users\sasha\life-in-arena-godot\build\web",
  [string]$Dst = "C:\Users\sasha\life-in-arena\godot"
)
# Публикация веб-сборки Godot с версионированными именами файлов (обход кэша GitHub Pages):
# index.<stamp>.pck / .wasm / .js + пропатченный index.html (executable + fileSizes + script src).
$ErrorActionPreference = "Stop"
$pckLen = (Get-Item (Join-Path $Src 'index.pck')).Length
$base = "index.$pckLen"

if (Test-Path $Dst) { Get-ChildItem $Dst -File | Remove-Item -Force } else { New-Item -ItemType Directory -Path $Dst | Out-Null }

foreach ($f in @('index.icon.png', 'index.apple-touch-icon.png', 'index.png', 'index.audio.worklet.js', 'index.audio.position.worklet.js')) {
  $p = Join-Path $Src $f
  if (Test-Path $p) { Copy-Item $p (Join-Path $Dst $f) }
}
Copy-Item (Join-Path $Src 'index.pck') (Join-Path $Dst "$base.pck")
Copy-Item (Join-Path $Src 'index.wasm') (Join-Path $Dst "$base.wasm")
Copy-Item (Join-Path $Src 'index.js') (Join-Path $Dst "$base.js")

$html = Get-Content (Join-Path $Src 'index.html') -Raw
$html = $html.Replace('"executable":"index"', "`"executable`":`"$base`"")
$html = $html.Replace('"index.pck":', "`"$base.pck`":").Replace('"index.wasm":', "`"$base.wasm`":")
$html = $html.Replace('<script src="index.js"></script>', "<script src=`"$base.js`"></script>")
Set-Content -Path (Join-Path $Dst 'index.html') -Value $html -NoNewline -Encoding UTF8

"published: $base (pck $pckLen bytes)"
Get-ChildItem $Dst -File | Select-Object Name, Length | Format-Table -AutoSize | Out-String
