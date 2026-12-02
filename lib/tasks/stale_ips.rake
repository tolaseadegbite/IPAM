# Report IPs still linked to devices but not responding. Dry-run by default:
#
#   bin/rails devices:stale_ips
#   bin/rails devices:stale_ips LIVE=1
namespace :devices do
  desc "Report (or with LIVE=1 release) device IPs that are dark/stale"
  task stale_ips: :environment do
    live = ENV["LIVE"] == "1"
    puts(live ? "LIVE stale IP cleanup" : "DRY-RUN (pass LIVE=1 to release)")

    stale = IpAddress.where.not(device_id: nil)
                     .where(
                       "reachability_status = ? OR (reachability_status = ? AND last_seen_at < ?)",
                       IpAddress.reachability_statuses[:down],
                       IpAddress.reachability_statuses[:unknown],
                       NetworkReconService::RECLAIM_AFTER.ago
                     )
                     .includes(:device, :subnet)
                     .order(:address)

    count = 0
    stale.find_each do |ip|
      device = ip.device
      count += 1
      puts "#{ip.address} (#{ip.subnet&.name}) on #{device&.name} — reach=#{ip.reachability_status} last_seen=#{ip.last_seen_at}"

      next unless live

      PaperTrail.request(whodunnit: "Stale IP cleanup") do
        ip.release
        NetworkEvent.create!(
          kind: :info,
          ip_address: ip.address.to_s,
          device: device,
          message: "Released stale #{ip.address} from '#{device&.name}'; returned to the available pool."
        )
      end
    end

    puts "#{count} stale device IP(s)#{live ? " released" : " found"}."
  end
end
