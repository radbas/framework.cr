require "../spec_helper"
require "yaml"

describe "Radbas::Framework::VERSION" do
  it "matches the version in shard.yml" do
    shard = YAML.parse(File.read(Path[__DIR__, "..", "..", "shard.yml"]))
    Radbas::Framework::VERSION.should eq shard["version"].as_s
  end
end
