require "spaceship"
require "net/http"
require "json"
require "base64"
require "tempfile"

def notice(text)
  puts "::notice::#{text.gsub("%", "%25").gsub("\r", "%0D").gsub("\n", "%0A")}"
end

def get(path, token, query = {})
  uri = URI("https://api.appstoreconnect.apple.com/v1/#{path}")
  uri.query = URI.encode_www_form(query) unless query.empty?
  req = Net::HTTP::Get.new(uri)
  req["Authorization"] = "Bearer #{token.text}"
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(req) }
  unless response.is_a?(Net::HTTPSuccess)
    codes = JSON.parse(response.body).fetch("errors", []).map { |e| e["code"] }.join(", ")
    raise "App Store Connect GET #{path.split('/').last}: #{response.code} #{codes}"
  end
  JSON.parse(response.body)
end

Tempfile.create(["asc-preflight", ".p8"]) do |key|
  key.binmode
  key.write(Base64.strict_decode64(ENV.fetch("ASC_PRIVATE_KEY_B64").strip))
  key.flush
  token = Spaceship::ConnectAPI::Token.create(
    key_id: ENV.fetch("ASC_KEY_ID"), issuer_id: ENV.fetch("ASC_ISSUER_ID"), filepath: key.path
  )
  versions = get("apps/6762064332/appStoreVersions", token, "filter[platform]" => "IOS", "filter[versionString]" => "0.12.0,0.13.0", "limit" => 10)
  versions.fetch("data").select { |v| ["0.12.0", "0.13.0"].include?(v.dig("attributes", "versionString")) }.each do |version|
    attrs = version.fetch("attributes")
    notice("Store version #{attrs['versionString']}: #{attrs['appVersionState']}, release #{attrs['releaseType']}")
  end
  builds = get("builds", token, "filter[app]" => "6762064332", "sort" => "-uploadedDate",
               "include" => "preReleaseVersion", "limit" => 5)
  trains = builds.fetch("included", []).to_h { |v| [v["id"], v.dig("attributes", "version")] }
  builds.fetch("data").sort_by { |b| b.dig("attributes", "uploadedDate").to_s }.last(2).each do |build|
    attrs = build.fetch("attributes")
    train = trains[build.dig("relationships", "preReleaseVersion", "data", "id")]
    notice("Build #{train} (#{attrs['version']}): #{attrs['processingState']}, uploaded #{attrs['uploadedDate']}")
  end
  versions.fetch("data").select { |v| v.dig("attributes", "versionString") == "0.12.0" }.each do |version|
    number = version.dig("attributes", "versionString")
    locals = get("appStoreVersions/#{version.fetch('id')}/appStoreVersionLocalizations", token)
    notice("Localizations for #{number}: #{locals.fetch('data').length}")
    locals.fetch("data").each do |locale|
      notice("Locale #{locale.dig('attributes', 'locale')}: release notes #{!locale.dig('attributes', 'whatsNew').to_s.empty?}, support URL #{!locale.dig('attributes', 'supportUrl').to_s.empty?}")
      sets = get("appStoreVersionLocalizations/#{locale.fetch('id')}/appScreenshotSets", token,
                 "include" => "appScreenshots")
      summary = sets.fetch("data").map do |set|
        size = set.dig("attributes", "screenshotDisplayType")
        count = set.dig("relationships", "appScreenshots", "data")&.length || 0
        "#{size}: #{count}"
      end.join(", ")
      notice("Screenshots #{number} #{locale.dig('attributes', 'locale')}: #{summary.empty? ? 'none' : summary}")
    end
  end
end
