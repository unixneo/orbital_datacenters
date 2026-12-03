require "test_helper"

class DebrisPageTest < ActionDispatch::IntegrationTest
  test "debris page presents both models, all sensitivity cases, and thresholds" do
    get debris_url

    assert_response :success
    assert_select "h1", /Orbital Debris & Cascades/
    assert_select "footer", /v#{Regexp.escape(ApplicationHelper::APP_VERSION)}\b/
    assert_select "section[aria-labelledby='model-title'] tbody tr", 18
    assert_select "section[aria-labelledby='sensitivity-title'] tbody tr", 8
    assert_select "section[aria-labelledby='threshold-title'] tbody tr", 4
    assert_select "section[aria-labelledby='authorization-title'] tbody tr", 3
    assert_match "77.23", response.body
    assert_match "60.320", response.body
    assert_match "800,120", response.body
  end
end
