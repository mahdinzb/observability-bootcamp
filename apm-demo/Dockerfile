FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
ARG PIP_INDEX_URL=https://pypi.org/simple
RUN pip install --no-cache-dir -i "${PIP_INDEX_URL}" -r requirements.txt
COPY app.py .
ENV ELASTIC_APM_SERVER_URL=http://apm-server:8200 \
    ELASTIC_APM_ENVIRONMENT=lab \
    ELASTIC_APM_TRANSACTION_SAMPLE_RATE=1.0 \
    ELASTIC_APM_CENTRAL_CONFIG=false \
    ELASTIC_APM_CAPTURE_BODY=off \
    ELASTIC_APM_CAPTURE_HEADERS=false
CMD ["python", "-u", "app.py"]
