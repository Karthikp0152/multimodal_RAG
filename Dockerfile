FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir torch==2.15.0 --index-url https://download.pytorch.org/whl/cpu
RUN pip install --no-cache-dir -r requirements.txt
ENV HF_HOME=/opt/huggingface
RUN python -c "\
from sentence_transformers import SentenceTransformer, CrossEncoder; \
SentenceTransformer('BAAI/bge-small-en-v1.5'); \
CrossEncoder('cross-encoder/ms-marco-MiniLM-L-6-v2'); \
SentenceTransformer('clip-ViT-B-32')" \
 && find /opt/huggingface/hub -name pytorch_model.bin -exec sh -c \
    'd=$(dirname "$1"); [ -e "$d/model.safetensors" ] && rm -f "$(readlink -f "$1")" "$1"' _ {} \;
ENV HF_HUB_OFFLINE=1