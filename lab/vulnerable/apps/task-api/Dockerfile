# =============================================================================
# Уязвимое REST API для CTF (Node.js/Express)
# =============================================================================
FROM node:20-alpine
WORKDIR /app
COPY package.json package-lock.json* ./
RUN npm install
COPY . .
EXPOSE 3000
CMD ["node", "server.js"]