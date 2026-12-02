require "test_helper"

class DeviceTest < ActiveSupport::TestCase
  test "should nullify network events when destroyed" do
    device = devices(:one)
    event = NetworkEvent.create!(kind: :info, message: "Recon probe", device: device)

    assert_difference "Device.count", -1 do
      device.destroy
    end

    assert_equal "Recon probe", event.reload.message
    assert_nil event.device_id
  end

  test "natural order sorts numeric suffixes numerically" do
    names = [
      "HQ-ACCT-11-PC", "HQ-ACCT-2-PC", "HQ-ACCT-1-PC",
      "HQ-ACCT-10-PC", "CANON-MF3010"
    ]
    names.each do |name|
      Device.create!(name: name, device_type: :desktop, status: :active, department: departments(:one))
    end

    assert_equal [
      "CANON-MF3010", "HQ-ACCT-1-PC", "HQ-ACCT-2-PC",
      "HQ-ACCT-10-PC", "HQ-ACCT-11-PC"
    ], Device.where(name: names).natural_order.pluck(:name)
  end

  test "should release ip addresses when destroyed" do
    device = devices(:one)
    ip = ip_addresses(:one)
    assert_equal device.id, ip.device_id

    device.destroy

    ip.reload
    assert_nil ip.device_id
    assert ip.available?
  end
end
