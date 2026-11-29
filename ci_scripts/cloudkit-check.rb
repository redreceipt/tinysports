require "spaceship"
require "net/http"
require "json"
require "base64"
require "tempfile"
require "open3"
require "time"

EXPECTED_CONTAINER = "iCloud.com.redreceipt.tinysports"
BUNDLES = { "iPhone" => "com.redreceipt.tinysports", "Watch" => "com.redreceipt.tinysports.watchkitapp" }.freeze

def get(path, token, query = {})
  uri = URI("https://api.appstoreconnect.apple.com/v1/#{path}")
  uri.query = URI.encode_www_form(query) unless query.empty?
  req = Net::HTTP::Get.new(uri)
  req["Authorization"] = "Bearer #{token.text}"
  resp = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 15, read_timeout: 25) { |http| http.request(req) }
  return [resp.code, []] unless resp.is_a?(Net::HTTPSuccess)
  [resp.code, JSON.parse(resp.body).fetch("data")]
rescue StandardError
  ["unavailable", []]
end

def entitlements(content)
  return nil if content.to_s.empty?
  Tempfile.create(["profile", ".mobileprovision"]) do |file|
    file.binmode
    file.write(Base64.decode64(content))
    file.flush
    plist, _, status = Open3.capture3("openssl", "cms", "-verify", "-noverify", "-inform", "DER", "-in", file.path)
    return nil unless status.success?
    extract = <<~'PY'
      import plistlib, json, sys
      p = plistlib.load(sys.stdin.buffer)
      e = p.get('Entitlements', {})
      print(json.dumps({
        "cloudKit": "CloudKit" in e.get('com.apple.developer.icloud-services', []),
        "container": sys.argv[1] in e.get('com.apple.developer.icloud-container-identifiers', []),
        "production": "Production" in e.get('com.apple.developer.icloud-container-environment', []),
      }))
    PY
    summary, _, result = Open3.capture3("python3", "-c", extract, EXPECTED_CONTAINER, stdin_data: plist)
    return result.success? ? JSON.parse(summary) : nil
  end
rescue StandardError
  nil
end

begin
  Tempfile.create(["asc-check", ".p8"]) do |key|
    key.binmode
    key.write(Base64.strict_decode64(ENV.fetch("ASC_PRIVATE_KEY_B64").strip))
    key.flush
    token = Spaceship::ConnectAPI::Token.create(
      key_id: ENV.fetch("ASC_KEY_ID"), issuer_id: ENV.fetch("ASC_ISSUER_ID"), filepath: key.path
    )
    BUNDLES.each do |label, identifier|
      status, ids = get("bundleIds", token, "filter[identifier]" => identifier,
                         "fields[bundleIds]" => "identifier", "limit" => 10)
      bid = ids.find { |item| item.dig("attributes", "identifier") == identifier }
      puts "::notice::#{label} bundle registered=#{!bid.nil?}, lookup=#{status}"
      next unless bid
      bid = bid.fetch("id")
      cap_status, caps = get("bundleIds/#{bid}/bundleIdCapabilities", token,
                             "limit" => 50)
      icloud = caps.find { |c| c.dig("attributes", "capabilityType") == "ICLOUD" }
      option_keys = (icloud&.dig("attributes", "settings") || []).flat_map do |setting|
        (setting["options"] || []).filter_map { |o| o["key"] }
      end
      puts "::notice::#{label} iCloud capability=#{cap_status == '200' ? !icloud.nil? : 'unknown'}, CloudKit option=#{option_keys.empty? ? 'not reported' : option_keys.any? { |x| x.include?('CLOUDKIT') }}, lookup=#{cap_status}"
      profile_status, profiles = get("bundleIds/#{bid}/profiles", token,
        "fields[profiles]" => "profileType,profileState,profileContent,expirationDate", "limit" => 200)
      store = profiles.filter { |p| p.dig("attributes", "profileType").to_s.end_with?("_APP_STORE") }
      active = store.filter { |p| p.dig("attributes", "profileState") == "ACTIVE" }
      decoded = active.sort_by { |p| p.dig("attributes", "expirationDate").to_s }.reverse.first(8).map do |p|
        content = p.dig("attributes", "profileContent")
        if content.to_s.empty?
          _, detail = get("profiles/#{p.fetch("id")}", token, "fields[profiles]" => "profileContent")
          content = detail.dig("attributes", "profileContent") if detail.is_a?(Hash)
        end
        entitlements(content)
      end
      puts "::notice::#{label} App Store profiles=#{store.size}, active=#{active.size}, sampled=#{decoded.size}, decodable=#{decoded.compact.size}, CloudKit=#{decoded.compact.count { |x| x['cloudKit'] }}, expected container=#{decoded.compact.count { |x| x['container'] }}, fully matching production=#{decoded.compact.count { |x| x.values.all? }}, lookup=#{profile_status}"
    end
  end
rescue StandardError
  puts "::error::CloudKit signing status unavailable; credential setup or response parsing failed."
  exit 1
end
