require "fileutils"
require "tmpdir"
require "zip"

files = ARGV
abort "usage: ruby script/theme_panoramic_decks.rb FILE.pptx [...]" if files.empty?

files.each do |file|
  workspace = Dir.mktmpdir("panoramic-theme")
  Zip::File.open(file) do |archive|
    archive.each do |entry|
      next unless entry.name == "ppt/theme/theme1.xml" || entry.name == "ppt/slideMasters/slideMaster1.xml"

      destination = File.join(workspace, entry.name)
      FileUtils.mkdir_p(File.dirname(destination))
      File.write(destination, entry.get_input_stream.read)
    end
  end

  theme_path = File.join(workspace, "ppt/theme/theme1.xml")
  theme = File.read(theme_path)
  {
    "accent1" => "0F766E",
    "accent2" => "B9D6D1",
    "accent3" => "1D4ED8",
    "accent4" => "059669",
    "accent5" => "B45309",
    "accent6" => "64748B"
  }.each do |name, color|
    theme.gsub!(%r{(<a:#{name}><a:srgbClr val=")[^"]+("/?></a:#{name}>|"/>)}, "\\1#{color}\\2")
  end
  theme.gsub!(/<a:majorFont>.*?<\/a:majorFont>/m, '<a:majorFont><a:latin typeface="Charter"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>')
  theme.gsub!(/<a:minorFont>.*?<\/a:minorFont>/m, '<a:minorFont><a:latin typeface="Inter"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont>')
  theme.gsub!('val="windowText" lastClr="000000"', 'val="windowText" lastClr="1E232A"')
  theme.gsub!('val="window" lastClr="FFFFFF"', 'val="window" lastClr="FAF8F5"')
  File.write(theme_path, theme)

  master_path = File.join(workspace, "ppt/slideMasters/slideMaster1.xml")
  master = File.read(master_path)
  master.gsub!('<p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1" /></p:bgRef></p:bg>', '<p:bg><p:bgPr><a:solidFill><a:srgbClr val="FAF8F5"/></a:solidFill><a:effectLst/></p:bgPr></p:bg>')
  File.write(master_path, master)

  replacement = "#{file}.tmp"
  Zip::File.open(replacement, create: true) do |output|
    Zip::File.open(file) do |archive|
      archive.each do |entry|
        path = entry.name == "ppt/theme/theme1.xml" || entry.name == "ppt/slideMasters/slideMaster1.xml" ? File.join(workspace, entry.name) : nil
        output.get_output_stream(entry.name) do |stream|
          stream.write(path ? File.read(path) : entry.get_input_stream.read)
        end
      end
    end
  end
  File.rename(replacement, file)
ensure
  FileUtils.remove_entry(workspace) if workspace && File.exist?(workspace)
end
