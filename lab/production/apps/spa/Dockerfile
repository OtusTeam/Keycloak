# ─── Stage 1: Build (Vite inlines VITE_* at compile time) ───────
FROM node:20-alpine AS build

WORKDIR /app

ARG VITE_OIDC_AUTHORITY=https://auth.iam-course.local/realms/iam-course
ARG VITE_OIDC_CLIENT_ID=spa-app
ARG VITE_OIDC_REDIRECT_URI=https://app.iam-course.local/callback
ARG VITE_OIDC_POST_LOGOUT_REDIRECT_URI=https://app.iam-course.local/
ARG VITE_API_BASE_URL=https://api.iam-course.local

ENV VITE_OIDC_AUTHORITY=$VITE_OIDC_AUTHORITY \
    VITE_OIDC_CLIENT_ID=$VITE_OIDC_CLIENT_ID \
    VITE_OIDC_REDIRECT_URI=$VITE_OIDC_REDIRECT_URI \
    VITE_OIDC_POST_LOGOUT_REDIRECT_URI=$VITE_OIDC_POST_LOGOUT_REDIRECT_URI \
    VITE_API_BASE_URL=$VITE_API_BASE_URL

COPY package.json ./
RUN npm install

COPY . .
RUN npm run build

# ─── Stage 2: Serve ────────────────────────────────────────────
FROM nginx:1.27-alpine

COPY --from=build /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
