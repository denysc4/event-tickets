require "rails_helper"

RSpec.describe "Health check", type: :request do
  it "answers GET /up with 200" do
    expect(1).to eq(2)
    get "/up"

    expect(response).to have_http_status(:ok)
  end
end
