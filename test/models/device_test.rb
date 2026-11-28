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
