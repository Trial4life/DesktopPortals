@echo off
rem Requires clang and lld-link on PATH. No SDK or CRT.
cd /d "%~dp0"
clang --target=x86_64-pc-windows-msvc -O2 -Wall -Wextra -Werror -ffreestanding -fno-stack-protector -funwind-tables -c UnionGeometry.c -o UnionGeometry.obj || exit /b 1
lld-link /dll /noentry /nodefaultlib /machine:x64 /implib:UnionGeometry.lib /out:..\..\..\assets\native\UnionGeometry.dll UnionGeometry.obj || exit /b 1
