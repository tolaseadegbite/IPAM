require "test_helper"

class IpAddressTest < ActiveSupport::TestCase
  test "assignable scope includes responding unassigned addresses but not held or assigned ones" do
    subnet = subnets(:one)
    available = IpAddress.create!(subnet: subnet, address: "10.0.1.20", status: :available)
    responding = IpAddress.create!(
      subnet: subnet, address: "10.0.1.21", status: :active, reachability_status: :up
    )
    reserved = IpAddress.create!(subnet: subnet, address: "10.0.1.22", status: :reserved)
    blacklisted = IpAddress.create!(subnet: subnet, address: "10.0.1.23", status: :blacklisted)

    assert_includes IpAddress.assignable, available
    assert_includes IpAddress.assignable, responding
    assert_not_includes IpAddress.assignable, reserved
    assert_not_includes IpAddress.assignable, blacklisted
    assert_not_includes IpAddress.assignable, ip_addresses(:one)
  end

  test "option label marks responding addresses" do
    ip = IpAddress.create!(
      subnet: subnets(:one), address: "10.0.1.24", status: :available, reachability_status: :up
    )

    assert_equal "10.0.1.24 — responding", ip.option_label
  end

  test "assign_to links a device and marks the address active" do
    ip = IpAddress.create!(subnet: subnets(:one), address: "10.0.1.25", status: :available)

    ip.assign_to(devices(:one))

    assert_equal devices(:one).id, ip.reload.device_id
    assert ip.active?
  end

  test "release clears the device and returns the address to available" do
    ip = ip_addresses(:one)
    assert ip.active?

    assert ip.release

    assert_nil ip.reload.device_id
    assert ip.available?
  end
end
