param(
    [Parameter(Mandatory=$true)][string]$PackRoot,
    [string]$OutputRoot = 'assets/maps/mountain'
)

$ErrorActionPreference = 'Stop'

# Prepare an owned pack locally. This script contains no vendor map or image data.
$mountainPackRoot = (Resolve-Path -LiteralPath $PackRoot).Path
$mountainSourcePath = Join-Path $mountainPackRoot 'TiledMap Editor/Sample Scene2.tmx'
[xml]$mountainMap = Get-Content -LiteralPath $mountainSourcePath -Raw
if ($mountainMap.map.width -ne '50' -or $mountainMap.map.height -ne '30' -or $mountainMap.map.tilewidth -ne '32') {
    throw 'Expected the 50 x 30 Sample Scene2.tmx from Mountain V1.5.1.'
}
$mountainCollection = @($mountainMap.map.tileset | Where-Object { $_.firstgid -eq '3761' -and $_.source -eq 'Tilesets/Atlas-props-sprites.tsx' })
if ($mountainCollection.Count -ne 1) { throw 'Expected the original image-collection tileset reference.' }

$mountainFiles = @(
    'TiledMap Editor/Tilesets/Tileset-Terrain2.tsx',
    'TiledMap Editor/Tilesets/The depths-Tileset-wall1-4.tsx',
    'TiledMap Editor/Tilesets/Atlas-Props.tsx',
    'Tilesets/Tileset-Terrain2.png',
    'Tilesets/Tileset 4 - transp.png',
    'Props/Static/Atlas-props.png'
)
foreach ($mountainFile in $mountainFiles) {
    if (!(Test-Path -LiteralPath (Join-Path $mountainPackRoot $mountainFile) -PathType Leaf)) {
        throw "Required owned pack file is missing: $mountainFile"
    }
}

$mountainDestinationRoot = [IO.Path]::GetFullPath($OutputRoot)
if ($mountainDestinationRoot.TrimEnd('\','/').Equals($mountainPackRoot.TrimEnd('\','/'), [StringComparison]::OrdinalIgnoreCase) -or $mountainDestinationRoot.StartsWith($mountainPackRoot.TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Choose a separate output folder; the owned source pack must remain unchanged.'
}
$mountainMap.map.RemoveChild($mountainCollection[0]) | Out-Null
$mountainObjectLayers = @($mountainMap.map.objectgroup)
foreach ($mountainObjectLayer in $mountainObjectLayers) {
    $mountainMap.map.RemoveChild($mountainObjectLayer) | Out-Null
}
$mountainOmitted = 0
foreach ($mountainLayer in $mountainMap.map.layer) {
    if ($mountainLayer.data.encoding -ne 'csv') { throw 'Expected CSV tile layers.' }
    $mountainCells = @($mountainLayer.data.InnerText -split '[,\s]+' | Where-Object { $_ -ne '' })
    if ($mountainCells.Count -ne 1500) { throw "Unexpected tile count in $($mountainLayer.name)." }
    for ($mountainIndex = 0; $mountainIndex -lt $mountainCells.Count; $mountainIndex++) {
        $mountainGid = [long]$mountainCells[$mountainIndex]
        if ($mountainGid -ge 3761 -and $mountainGid -lt 4707) {
            if ($mountainLayer.name -ne 'props' -or $mountainIndex -ne 670 -or $mountainGid -ne 4112) {
                throw 'Unexpected collection tile; this script only supports the verified vendor scene.'
            }
            $mountainCells[$mountainIndex] = '0'
            $mountainOmitted++
        }
    }
    $mountainLayer.data.InnerText = "`n" + ($mountainCells -join ',') + "`n"
}
if ($mountainOmitted -ne 1) { throw 'Expected exactly one unsupported collection tile.' }
foreach ($mountainFile in $mountainFiles) {
    $mountainTarget = Join-Path $mountainDestinationRoot $mountainFile
    New-Item -ItemType Directory -Force -Path (Split-Path $mountainTarget -Parent) | Out-Null
    Copy-Item -LiteralPath (Join-Path $mountainPackRoot $mountainFile) -Destination $mountainTarget
}
$mountainOutput = Join-Path $mountainDestinationRoot 'TiledMap Editor/Sample Scene2-valthorne.tmx'
$mountainMap.Save($mountainOutput)
Write-Output "Prepared: $mountainOutput"
Write-Output 'Preserved all five tile-layer layouts except props cell (20,13), GID 4112.'
Write-Output 'Omitted three object layers and the image-collection tileset. Original pack unchanged.'
