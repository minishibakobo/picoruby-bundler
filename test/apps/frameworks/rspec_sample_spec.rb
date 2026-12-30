RSpec.describe "sample" do
  it "passes" do
    expect([3, 1, 2].sort).to eq([1, 2, 3])
  end

  it "fails" do
    expect("a").to eq("b")
  end
end
