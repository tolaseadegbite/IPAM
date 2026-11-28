require "application_system_test_case"

class RespondingIpRegistrationTest < ApplicationSystemTestCase
  setup do
    @user = users(:lazaro_nixon)
    @ip = IpAddress.create!(
      subnet: subnets(:one), address: "10.0.1.88", status: :active, reachability_status: :up
    )

    visit sign_in_path
    fill_in "Username", with: @user.username
    fill_in "Password", with: "Secret1*3*5*"
    click_on "Sign in"
    assert_text "Needs attention"
  end

  test "can register a device onto a responding IP" do
    visit new_device_url(department_id: departments(:one).id)

    fill_in "Hostname", with: "Responding IP Probe"
    find("#subnet_filter_interface-new").select(subnets(:one).name)

    within("#ip_options_interface-new") do
      assert_selector "option", text: "10.0.1.88 — responding"
      find("select").select("10.0.1.88 — responding")
    end

    click_button "Save Device"

    assert_text "Device registered."
    device = Device.find_by!(name: "Responding IP Probe")
    assert_equal [ @ip.id ], device.ip_address_ids
    assert @ip.reload.active?
  end
end
