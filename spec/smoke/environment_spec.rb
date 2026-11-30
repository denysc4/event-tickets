require "rails_helper"

RSpec.describe "Environment" do
  it "runs the test database on PostgreSQL 17" do
    version = ActiveRecord::Base.connection.select_value("SHOW server_version")

    expect(version).to start_with("17.")
  end

  it "runs the Ruby version pinned in .ruby-version" do
    pinned = Rails.root.join(".ruby-version").read.strip.delete_prefix("ruby-")

    expect(RUBY_VERSION).to eq(pinned)
  end
end
