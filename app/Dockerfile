FROM python:3.13-slim

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY *.py ./

# Version, colour and fault are baked into the image, so v1, v2 and the
# faulty release are genuinely different images (as in a real release).
ARG APP_VERSION=dev
ARG APP_COLOR=#2563eb
ARG APP_FAULT=
ENV APP_VERSION=${APP_VERSION} APP_COLOR=${APP_COLOR} APP_FAULT=${APP_FAULT} \
    PYTHONUNBUFFERED=1

RUN useradd --uid 10001 --no-create-home app
USER 10001
EXPOSE 8080

# Single process: uvicorn handles SIGTERM by finishing in-flight requests.
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8080", "--no-access-log"]
