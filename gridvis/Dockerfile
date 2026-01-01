# Stage 1: Build the Angular app
FROM node:20-alpine AS build

WORKDIR /app

# Copy package.json and install dependencies
COPY package.json ./
RUN npm install

# Copy the rest of the app and build
COPY . .
RUN npm run build

# Stage 2: Serve via Nginx
FROM nginx:alpine

# Copy the build output to Nginx HTML folder
COPY --from=build /app/dist/torus-playground/browser /usr/share/nginx/html
# Note: if using older Angular builder, path might be /app/dist/torus-playground

COPY nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80
