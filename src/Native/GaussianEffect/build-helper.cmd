@echo off
rem Requires clang and lld-link on PATH. No Windows SDK or third-party runtime.
cd /d "%~dp0"
clang --target=x86_64-pc-windows-msvc -O2 -Wall -Wextra -Werror -ffreestanding -fno-stack-protector -funwind-tables -c GaussianEffect.c -o GaussianEffect.obj || exit /b 1
lld-link /dll /noentry /nodefaultlib /machine:x64 /out:..\..\..\assets\native\GaussianEffect.dll GaussianEffect.obj || exit /b 1
