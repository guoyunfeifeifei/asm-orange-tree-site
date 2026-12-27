#requires -Version 5
$ErrorActionPreference='Stop'
$root = $PSScriptRoot
Set-Location $root
$nasm = Join-Path $root 'tools\nasm\nasm-2.16.03\nasm.exe'
$build = Join-Path $root 'build'
$public = Join-Path $root 'public'
New-Item -ItemType Directory -Force -Path $build,$public | Out-Null
& $nasm -f win64 (Join-Path $root 'src\tree.asm') -o (Join-Path $build 'tree.obj') -l (Join-Path $build 'tree.lst')
if($LASTEXITCODE -ne 0){ throw 'nasm failed' }
$vs = & 'C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe' -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$link = Get-ChildItem (Join-Path $vs 'VC\Tools\MSVC') -Directory | Sort-Object Name -Descending | ForEach-Object { Join-Path $_.FullName 'bin\Hostx64\x64\link.exe' } | Select-Object -First 1
$kit = Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\Lib' -Directory | Where-Object { $_.Name -match '^10\.' } | Sort-Object Name -Descending | Select-Object -First 1
$lib = Join-Path $kit.FullName 'um\x64'
$obj = Join-Path $build 'tree.obj'
$exe = Join-Path $build 'treegen.exe'
& $link /nologo /subsystem:console /entry:main /nodefaultlib "/libpath:$lib" "/out:$exe" $obj kernel32.lib
if($LASTEXITCODE -ne 0){ throw 'link failed' }
Write-Output "built $exe"
if(-not $args.Contains('--nolink-only')){
  $seed = if($args.Count -gt 0){ $args[0] } else { '1592602197' }
  $out = Join-Path $public 'tree.bin'
  & $exe $seed $out
  if($LASTEXITCODE -ne 0){ throw "treegen failed exit=$LASTEXITCODE" }
  $f = Get-Item $out
  Write-Output ("generated {0} ({1:N0} bytes) seed={2}" -f $f.Name,$f.Length,$seed)
}

