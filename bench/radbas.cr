require "./app"

server = HTTP::Server.new(bench_app)
server.bind_tcp("127.0.0.1", ARGV[0].to_i)
server.listen
