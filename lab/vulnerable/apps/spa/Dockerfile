FROM node:20-alpine AS build
WORKDIR /app

ARG VITE_OIDC_AUTHORITY=http://localhost:8080/realms/ctf-realm
ARG VITE_OIDC_CLIENT_ID=spa-vulnerable
ARG VITE_OIDC_REDIRECT_URI=http://localhost:3001/callback
ARG VITE_OIDC_POST_LOGOUT_REDIRECT_URI=http://localhost:3001/
ARG VITE_API_BASE_URL=http://localhost:3002

ENV VITE_OIDC_AUTHORITY=$VITE_OIDC_AUTHORITY \
    VITE_OIDC_CLIENT_ID=$VITE_OIDC_CLIENT_ID \
    VITE_OIDC_REDIRECT_URI=$VITE_OIDC_REDIRECT_URI \
    VITE_OIDC_POST_LOGOUT_REDIRECT_URI=$VITE_OIDC_POST_LOGOUT_REDIRECT_URI \
    VITE_API_BASE_URL=$VITE_API_BASE_URL

COPY package.json package-lock.json* ./
RUN npm install
COPY . .
RUN npm run build

FROM nginx:1.27-alpine
COPY --from=build /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
