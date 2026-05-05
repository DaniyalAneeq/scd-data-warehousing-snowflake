@echo off
REM ===========================================================================
REM Open an SSH session to the EC2 instance provisioned by Terraform.
REM
REM Usage:
REM   ec2connect.bat                                (uses defaults below)
REM   ec2connect.bat <ec2-public-dns>               (override host)
REM   ec2connect.bat <ec2-public-dns> <pem-path>    (override host + key)
REM
REM You can also set PEM_FILE and EC2_HOST as environment variables.
REM ===========================================================================

setlocal

if "%PEM_FILE%"=="" set "PEM_FILE=..\terraform\ec2-scd-warehousing-us-west-2-tf.pem"
if "%EC2_HOST%"=="" set "EC2_HOST=<ec2-public-dns>"
if "%EC2_USER%"=="" set "EC2_USER=ec2-user"

if not "%~1"=="" set "EC2_HOST=%~1"
if not "%~2"=="" set "PEM_FILE=%~2"

ssh -i "%PEM_FILE%" %EC2_USER%@%EC2_HOST% -o "ServerAliveInterval=3600"

endlocal
