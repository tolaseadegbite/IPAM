# Report devices that break the estate IP policy. Dry-run only: it never
# changes links. Use the device form or IpAddress#release to fix a row.
#
#   bin/rails device_policy:report
namespace :device_policy do
  desc "List devices whose current IPs violate DeviceSubnetPolicy (dry-run)"
  task report: :environment do
    problems = []

    Device.includes(ip_addresses: :subnet).find_each do |device|
      violations = DeviceSubnetPolicy.violations(
        device.ip_address_ids,
        exempt: device.infrastructure?
      )
      next if violations.empty?

      problems << [ device, violations ]
    end

    if problems.empty?
      puts "No device policy violations."
      next
    end

    problems.each do |device, violations|
      puts "#{device.id} #{device.name} (multi-homed: #{device.infrastructure?})"
      device.ip_addresses.each { |ip| puts "  #{ip.address}  #{ip.subnet&.name}  #{ip.status}" }
      violations.each { |message| puts "  ! #{message}" }
    end
    puts "#{problems.size} device(s) violate the policy."
  end
end
