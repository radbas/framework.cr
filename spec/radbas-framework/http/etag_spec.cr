require "../../spec_helper"

private alias ETag = Radbas::Framework::ETag

private def parse(header : String?) : ETag::Condition?
  ETag::Condition.parse(header)
end

describe Radbas::Framework::ETag do
  it "writes strong and weak tags" do
    ETag.strong(42).to_s.should eq %("42")
    ETag.weak("a-1").to_s.should eq %(W/"a-1")
    ETag.strong("").to_s.should eq %("")
  end

  it "rejects values an entity tag can't hold" do
    expect_raises(ArgumentError) { ETag.strong(%(a"b)) }
    expect_raises(ArgumentError) { ETag.strong("a b") }
  end

  it "compares strongly and weakly" do
    ETag.strong("1").strong_match?(ETag.strong("1")).should be_true
    ETag.strong("1").strong_match?(ETag.weak("1")).should be_false
    ETag.weak("1").strong_match?(ETag.weak("1")).should be_false
    ETag.strong("1").strong_match?(ETag.strong("2")).should be_false
    ETag.weak("1").weak_match?(ETag.strong("1")).should be_true
    ETag.weak("1").weak_match?(ETag.weak("2")).should be_false
  end

  describe ETag::Condition do
    it "is nil without a header" do
      parse(nil).should be_nil
    end

    it "parses a list of strong and weak tags" do
      condition = parse(%( "a", W/"b" ,, "c,d"\t,"" )).should_not be_nil
      condition.tags.should eq [ETag.strong("a"), ETag.weak("b"), ETag.strong("c,d"), ETag.strong("")]
      condition.wildcard?.should be_false
      condition.malformed?.should be_false
    end

    it "parses what to_s writes" do
      tags = [ETag.strong("x"), ETag.weak("y")]
      parse(tags.join(", ")).try(&.tags).should eq tags
    end

    it "parses *" do
      condition = parse(" * ").should_not be_nil
      condition.wildcard?.should be_true
      condition.tags.should be_empty
    end

    it "marks malformed headers, which never match" do
      [%(42), %("a), %(*, "a"), %("a" "b"), %(w/"a"), %(W/ "a"), %("a b")].each do |header|
        condition = parse(header).should_not be_nil
        condition.malformed?.should be_true
        condition.tags.should be_empty
        condition.strong_match?(ETag.strong("42")).should be_false
        condition.weak_match?(ETag.strong("42")).should be_false
      end
      parse(String.new(Bytes[0x22, 0xff, 0x22])).try(&.malformed?).should be_true
    end

    it "parses non-ASCII tags" do
      parse(%("é")).try(&.tags).should eq [ETag.strong("é")]
    end

    it "matches If-Match strongly" do
      condition = parse(%("1", W/"2")).should_not be_nil
      condition.strong_match?(ETag.strong("1")).should be_true
      condition.strong_match?(ETag.strong("2")).should be_false
      condition.strong_match?(nil).should be_false
    end

    it "matches If-None-Match weakly" do
      condition = parse(%(W/"2")).should_not be_nil
      condition.weak_match?(ETag.strong("2")).should be_true
      condition.weak_match?(ETag.weak("3")).should be_false
    end

    it "matches * with any current representation" do
      condition = parse("*").should_not be_nil
      condition.strong_match?(ETag.weak("1")).should be_true
      condition.weak_match?(ETag.strong("1")).should be_true
      condition.strong_match?(nil).should be_false
    end

    it "never matches an empty list" do
      condition = parse("").should_not be_nil
      condition.malformed?.should be_false
      condition.strong_match?(ETag.strong("1")).should be_false
    end
  end
end
