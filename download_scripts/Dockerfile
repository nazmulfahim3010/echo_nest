FROM python:3.11-slim

RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY requirements-companion.txt .
RUN pip install --no-cache-dir -r requirements-companion.txt

COPY companion_server.py .

ENV PORT=10000
EXPOSE 10000

CMD ["sh", "-c", "gunicorn companion_server:app --bind 0.0.0.0:${PORT:-10000} --workers 2 --threads 4 --timeout 180"]
