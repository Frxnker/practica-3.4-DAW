FROM nginx:1.31.10

RUN apt-get update

RUN apt-get install -y curl && apt-get install -y git && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

RUN git clone https://github.com/josejuansanchez/2048.git && mv 2048 /usr/share/nginx/html

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]