require "test_helper"

class NetworkReconDriftTest < ActiveSupport::TestCase
  setup do
    @service = NetworkReconService.new
    @mac = "aa:bb:cc:dd:ee:01"
    @device = Device.create!(
      name: "Drift Probe", device_type: :desktop, status: :active,
      department: departments(:one), mac_address: @mac
    )
  end

  def ip_for(subnet, host, device: nil)
    base = subnet.network_address.to_s.split("/").first.split(".")[0..2].join(".")
    IpAddress.create!(
      subnet: subnet, address: "#{base}.#{host}",
      status: device ? :active : :available, device: device
    )
  end

  def drift_to(ip)
    @service.send(
      :process_host_update,
      ip,
      { ip: ip.address.to_s, mac: @mac },
      { @mac => @device }
    )
  end

  test "normal device drift releases all previous links across subnets" do
    old_a = ip_for(subnets(:one), 60, device: @device)
    old_b = ip_for(subnets(:two), 61, device: @device)
    new_ip = ip_for(subnets(:two), 62)

    drift_to(new_ip)

    assert_nil old_a.reload.device_id
    assert_predicate old_a, :available?
    assert_nil old_b.reload.device_id
    assert_predicate old_b, :available?
    assert_equal @device.id, new_ip.reload.device_id
    assert_predicate new_ip, :active?
  end

  test "claiming a free IP records an assigned event, not drift" do
    new_ip = ip_for(subnets(:one), 70)

    drift_to(new_ip)

    assert_equal @device.id, new_ip.reload.device_id
    assert NetworkEvent.where(device: @device, kind: :assigned).exists?
    assert_not NetworkEvent.where(device: @device, kind: :drift).exists?
  end

  test "moving from an existing IP records a drift event" do
    old_ip = ip_for(subnets(:one), 71, device: @device)
    new_ip = ip_for(subnets(:two), 72)

    drift_to(new_ip)

    assert_nil old_ip.reload.device_id
    assert NetworkEvent.where(device: @device, kind: :drift).exists?
    assert_not NetworkEvent.where(device: @device, kind: :assigned).exists?
  end

  test "multi-homed device releases a stale cross-subnet link on drift" do
    @device.update!(infrastructure: true)
    stale = ip_for(subnets(:one), 66, device: @device)
    stale.update!(reachability_status: :down, last_seen_at: 1.month.ago)
    new_ip = ip_for(subnets(:two), 67)

    drift_to(new_ip)

    assert_nil stale.reload.device_id
    assert_predicate stale, :available?
    assert_equal @device.id, new_ip.reload.device_id
  end

  test "multi-homed device keeps cross-subnet links and releases only the same-subnet link" do
    @device.update!(infrastructure: true)
    same_subnet = ip_for(subnets(:two), 63, device: @device)
    other_subnet = ip_for(subnets(:one), 64, device: @device)
    new_ip = ip_for(subnets(:two), 65)

    drift_to(new_ip)

    assert_nil same_subnet.reload.device_id
    assert_predicate same_subnet, :available?
    assert_equal @device.id, other_subnet.reload.device_id
    assert_equal @device.id, new_ip.reload.device_id
  end
end
