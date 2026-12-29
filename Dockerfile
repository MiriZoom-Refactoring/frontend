# 빌드 결과물은 CPU 종류와 무관해 빌드 서버에서 한 번만 만듭니다.
FROM --platform=$BUILDPLATFORM node:24-alpine AS build
WORKDIR /app

ARG VITE_API_BASE_URL=/api
ARG VITE_KAKAO_JS_KEY
ENV VITE_API_BASE_URL=$VITE_API_BASE_URL
ENV VITE_KAKAO_JS_KEY=$VITE_KAKAO_JS_KEY
ENV HUSKY=0

COPY package*.json ./
RUN npm ci
COPY . .
RUN npm run build

FROM nginx:alpine
COPY --from=build /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
EXPOSE 80
