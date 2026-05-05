@echo off
REM ===========================================================================
REM SSH into the EC2 instance with all UI ports tunnelled to localhost.
REM
REM Usage:
REM   portforwarding.bat                                (uses defaults below)
REM   portforwarding.bat <ec2-public-dns>
REM   portforwarding.bat <ec2-public-dns> <pem-path>
REM
REM You can also set PEM_FILE and EC2_HOST as environment variables.
REM
REM Local UIs once connected:
REM   NiFi       : http://localhost:2080/nifi/
REM   JupyterLab : http://localhost:4888/lab
REM ===========================================================================

setlocal

if "%PEM_FILE%"=="" set "PEM_FILE=..\terraform\ec2-scd-warehousing-us-west-2-tf.pem"
if "%EC2_HOST%"=="" set "EC2_HOST=<ec2-public-dns>"
if "%EC2_USER%"=="" set "EC2_USER=ec2-user"

if not "%~1"=="" set "EC2_HOST=%~1"
if not "%~2"=="" set "PEM_FILE=%~2"

ssh -i "%PEM_FILE%" %EC2_USER%@%EC2_HOST% -o "ServerAliveInterval=3600" ^
    -L 2080:localhost:2080  ^
    -L 2081:localhost:2041  ^
    -L 3077:localhost:3077  ^
    -L 3180:localhost:3180  ^
    -L 4080:localhost:4080  ^
    -L 4090:localhost:4090  ^
    -L 4141:localhost:4141  ^
    -L 4888:localhost:4888  ^
    -L 4889:localhost:4889  ^
    -L 8050:localhost:8050  ^
    -L 8051:localhost:8051  ^
    -L 50010:localhost:50010 ^
    -L 50070:localhost:50070 ^
    -L 50075:localhost:50075

endlocal
