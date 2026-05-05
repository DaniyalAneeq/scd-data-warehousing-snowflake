# Notes

Operator helpers and reference material for the SCD-on-Snowflake pipeline.

| File                  | Purpose                                                                  |
| --------------------- | ------------------------------------------------------------------------ |
| `commands.sh`         | EC2 + Docker bootstrap recipe. Uses `PEM_FILE` / `EC2_HOST` env vars.    |
| `ec2connect.bat`      | Windows one-liner to SSH into the EC2 host.                              |
| `portforwarding.bat`  | Windows SSH session with all NiFi / JupyterLab / HDFS ports tunnelled.   |
| `presentation.ipynb`  | Walkthrough notebook (slides + screenshots).                             |
| `images/`             | Architecture diagrams referenced from the root `README.md`.              |

## Configuring the helpers

Both `.bat` files read `PEM_FILE` and `EC2_HOST` from the environment, fall back
to the Terraform-generated key path, and accept positional overrides:

```bat
:: Use defaults (key under ../terraform/, host placeholder)
ec2connect.bat

:: Pass the host once
ec2connect.bat ec2-12-34-56-78.us-west-2.compute.amazonaws.com

:: Or set them globally for the session
set EC2_HOST=ec2-12-34-56-78.us-west-2.compute.amazonaws.com
set PEM_FILE=C:\keys\my-key.pem
portforwarding.bat
```

`commands.sh` follows the same pattern with shell variables; export `PEM_FILE`
and `EC2_HOST` before sourcing or copy-pasting individual blocks.

## Forwarded ports at a glance

| Port    | Service                       |
| ------- | ----------------------------- |
| 2080    | Apache NiFi UI                |
| 4888    | JupyterLab                    |
| 8050    | Spark UI (JupyterLab image)   |
| 4141    | NiFi Site-to-Site             |
| 50070   | HDFS NameNode UI (if used)    |
| 50075   | HDFS DataNode UI (if used)    |
