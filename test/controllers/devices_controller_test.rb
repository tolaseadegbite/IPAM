require "test_helper"

class DevicesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:lazaro_nixon)
  end

  test "should show device" do
    get device_url(devices(:one))
    assert_response :success
  end

  test "index orders device names naturally" do
    names = [ "HQ-ACCT-11-PC", "HQ-ACCT-2-PC", "HQ-ACCT-1-PC" ]
    names.each do |name|
      Device.create!(name: name, device_type: :desktop, status: :active, department: departments(:one))
    end

    get devices_url

    assert_response :success
    by_position = names.map { |name| [ response.body.index(name), name ] }.sort
    assert_equal [ "HQ-ACCT-1-PC", "HQ-ACCT-2-PC", "HQ-ACCT-11-PC" ], by_position.map(&:last)
  end

  test "assigning an IP starts a fresh observation window" do
    device = devices(:one)
    ip = IpAddress.create!(
      subnet: subnets(:two), address: "10.0.2.90", status: :available,
      reachability_status: :down, last_seen_at: 1.month.ago
    )

    assert_difference "NetworkEvent.count", 1 do
      patch device_url(device), params: { device: { name: device.name, ip_address_ids: [ ip.id ] } }
    end

    assert_response :redirect
    ip.reload
    assert_equal device.id, ip.device_id
    assert_predicate ip, :reachability_status_unknown?
    assert ip.last_seen_at > 1.minute.ago
    assert NetworkEvent.where(device: device, kind: :assigned).exists?
  end

  test "show reflects per-IP reachability on a multi-IP device" do
    device = devices(:one)
    device.ip_addresses.first.update!(reachability_status: :up)
    IpAddress.create!(
      subnet: subnets(:two), address: "10.0.2.90", status: :active,
      device: device, reachability_status: :down
    )

    get device_url(device)

    assert_response :success
    assert_includes response.body, "1 of 2 IPs responding"
    assert_includes response.body, "Responding"
    assert_includes response.body, "Offline"
  end

  test "should not show matching summary for blank filters" do
    # Cleared forms submit empty q values; the summary must only reflect
    # truly active filters.
    get devices_url(q: { name_cont: "", status_eq: "" })
    assert_response :success
    assert_select "p", text: /matching your filters/, count: 0
  end

  test "should not show matching summary for sort only" do
    get devices_url(q: { s: "name asc" })
    assert_response :success
    assert_select "p", text: /matching your filters/, count: 0
  end

  test "should show matching summary for real filters" do
    get devices_url(q: { name_cont: "Device One" })
    assert_response :success
    assert_select "p", text: /matching your filters/, count: 1
  end

  test "create without frame falls back to redirect" do
    assert_difference "Device.count" do
      post devices_url(format: :turbo_stream), params: { device: { name: "Redirect Probe", device_type: "laptop",
                                                                   status: "active", department_id: departments(:one).id } }
    end
    assert_redirected_to device_url(Device.last)
  end

  test "create lands on show page" do
    post devices_url, params: { device: { name: "Show Probe", device_type: "laptop",
                                          status: "active", department_id: departments(:one).id } }
    assert_redirected_to device_url(Device.last)
  end

  test "update returns to index when edited from there" do
    get edit_device_url(devices(:one)), headers: { "Referer" => devices_url }
    patch device_url(devices(:one)), params: { device: { notes: "Origin probe" } }
    assert_redirected_to devices_url
  end

  test "update returns to show when edited from there" do
    get edit_device_url(devices(:one)), headers: { "Referer" => device_url(devices(:one)) }
    patch device_url(devices(:one)), params: { device: { notes: "Origin probe" } }
    assert_redirected_to device_url(devices(:one))
  end

  test "update falls back to show page without origin" do
    patch device_url(devices(:one)), params: { device: { notes: "Fallback probe" } }
    assert_redirected_to device_url(devices(:one))
  end

  test "update ignores hostile origin" do
    get edit_device_url(devices(:one)), headers: { "Referer" => "http://evil.example.com/x" }
    patch device_url(devices(:one)), params: { device: { notes: "Hostile probe" } }
    assert_redirected_to device_url(devices(:one))
  end

  test "destroy succeeds when device has network events" do
    device = devices(:one)
    event = NetworkEvent.create!(kind: :info, message: "Recon probe", device: device)

    assert_difference "Device.count", -1 do
      delete device_url(device)
    end

    assert_redirected_to devices_url
    assert_nil event.reload.device_id
  end
end
