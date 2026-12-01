# The Azure-to-AWS credential sidecar (hackforla/incubator#312). See README.md.
FROM python:3.12-slim

WORKDIR /app
COPY sidecar.py .

# Any unprivileged user will do; the sidecar needs no files and binds a high port.
USER nobody

# Exec form: App Service does not run startup commands through a shell.
CMD ["python", "-u", "sidecar.py"]
