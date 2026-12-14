require "../spec_helper"

describe Radbas::Framework::TestClient do
  app = build_app do |builder|
    builder.add Radbas::Framework::BodyParsingMiddleware.new
    builder.get "/users/:id", &.response.text("user")
    builder.post "/users" do |context|
      context.response.json({name: context.json.try(&.["name"]?)}, status: :created)
    end
  end
  client = Radbas::Framework::TestClient.new(app)

  it "returns the response" do
    response = client.get("/users/1")
    response.status.should eq HTTP::Status::OK
    response.headers["Content-Type"].should eq "text/plain; charset=utf-8"
    response.body.should eq "user"
  end

  it "sends headers and body" do
    headers = HTTP::Headers{"Content-Type" => "application/json"}
    response = client.post("/users", headers, %({"name":"John"}))
    response.status.should eq HTTP::Status::CREATED
    response.body.should eq %({"name":"John"})
  end

  it "reads no body for HEAD" do
    response = client.head("/users/1")
    response.headers["Content-Length"].should eq "4"
    response.body.should be_empty
  end

  it "returns error responses" do
    client.delete("/users/1").status.should eq HTTP::Status::METHOD_NOT_ALLOWED
    client.get("/missing").status.should eq HTTP::Status::NOT_FOUND
  end
end
