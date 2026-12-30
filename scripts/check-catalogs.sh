#!/usr/bin/env bash
# Fails when a String Catalog of the app breaks a rule (rules: docs/agents/testing.md, Localization catalog):
#   - a string has no translator comment (or a blank one)
#   - a string or one of its plural/device variations is in the state needs_review, in any language
#   - a translation has an empty value, in any language: it compiles to a blank string and hides the English text
#   - a string is missing, or not translated yet, in a required language
#   - a plural of a required language lacks a CLDR category of that language
#   - a permission text of project.yml (INFOPLIST_KEY_...UsageDescription) is not in InfoPlist.xcstrings
#   scripts/check-catalogs.sh [repo root]    root defaults to the repository
#
# Checks App/Breathnest/Localizable.xcstrings and, when there is one, App/Breathnest/InfoPlist.xcstrings.
# Languages required: the environment variable CATALOG_REQUIRED_LANGUAGES, a space separated list of
# en cs sk de fr es. Default: all six.
# A string with "shouldTranslate": false (for example the exercise name 4-7-8) needs a comment, not translations.
# A string with no localizations at all is its own English value (the key), so it counts as English.
# Needs ruby (ships with macOS and the ubuntu runners), like scripts/check-docs.sh.
set -euo pipefail

root=${1:-$(git rev-parse --show-toplevel)}
[[ -d "$root" ]] || { echo "check-catalogs: no such directory '$root'" >&2; exit 1; }

export CATALOG_REQUIRED_LANGUAGES=${CATALOG_REQUIRED_LANGUAGES-en cs sk de fr es}

ruby -E UTF-8 -rjson -e '
  root = ARGV[0]
  declared = %w[en cs sk de fr es]
  # CLDR plural categories of each language, as Xcode writes them.
  categories = {
    "en" => %w[one other], "de" => %w[one other],
    "cs" => %w[one few many other], "sk" => %w[one few many other],
    "fr" => %w[one many other], "es" => %w[one many other]
  }
  required = ENV["CATALOG_REQUIRED_LANGUAGES"].split
  bad = []

  (required - declared).each do |lang|
    bad << "CATALOG_REQUIRED_LANGUAGES names #{lang}, the app is declared in #{declared.join(" ")}"
  end
  required &= declared

  main = "App/Breathnest/Localizable.xcstrings"
  info_plist = "App/Breathnest/InfoPlist.xcstrings"
  catalogs = {}
  [main, info_plist].each do |name|
    path = File.join(root, name)
    unless File.file?(path)
      bad << "#{name} does not exist" if name == main
      next
    end
    begin
      catalogs[name] = JSON.parse(File.read(path))
    rescue JSON::ParserError => e
      bad << "#{name} is not valid JSON (#{e.message.lines.first.strip})"
    end
  end

  project = File.join(root, "project.yml")
  if File.file?(project)
    File.read(project).scan(/INFOPLIST_KEY_(\w+UsageDescription)/).flatten.each do |key|
      next if catalogs.dig(info_plist, "strings", key)
      bad << "#{info_plist} has no entry for #{key}, a permission text of project.yml"
    end
  end

  catalogs.each do |name, data|
    next unless data.is_a?(Hash)
    source = data["sourceLanguage"] || "en"
    strings = data["strings"] || {}

    # Every hash that holds a "state" under a node, with the path to it, for needs_review and "translated".
    units = lambda do |node, path, acc|
      case node
      when Hash
        acc << [path, node["stringUnit"]] if node["stringUnit"].is_a?(Hash)
        node.each { |k, v| units.call(v, path + [k], acc) unless k == "stringUnit" }
      end
      acc
    end

    # Every plural variation of a node: the list of its categories.
    plurals = lambda do |node, acc|
      return acc unless node.is_a?(Hash)
      node.each do |k, v|
        next unless v.is_a?(Hash)
        if k == "variations" && v["plural"].is_a?(Hash)
          acc << v["plural"].keys
          v["plural"].each_value { |category| plurals.call(category, acc) }
          v.each { |vk, vv| plurals.call(vv, acc) unless vk == "plural" }
        else
          plurals.call(v, acc)
        end
      end
      acc
    end

    strings.each do |key, entry|
      entry = {} unless entry.is_a?(Hash)
      label = name == main ? key.inspect : "#{File.basename(name)} #{key.inspect}"
      comment = entry["comment"]
      bad << "#{label} has no translator comment" if comment.to_s.strip.empty?

      locs = entry["localizations"].is_a?(Hash) ? entry["localizations"] : {}
      locs.each do |lang, loc|
        units.call(loc, [], []).each do |path, unit|
          where = ([lang] + path).join("/")
          bad << "#{label} [#{where}] is in the state needs_review" if unit["state"] == "needs_review"
          # An empty value compiles to a blank string and does not fall back to English: the screen shows nothing.
          bad << "#{label} [#{where}] has an empty value, give it the English text with state new" if unit["value"].to_s.empty?
        end
      end

      next if entry["shouldTranslate"] == false

      required.each do |lang|
        loc = locs[lang]
        if loc.nil?
          # No localizations at all: the key is the source string.
          bad << "#{label} [#{lang}] has no translation" unless lang == source && locs.empty?
          next
        end
        found = units.call(loc, [], [])
        if found.empty?
          bad << "#{label} [#{lang}] has no translation"
        end
        found.each do |path, unit|
          next if unit["state"] == "needs_review"
          if unit["state"] != "translated" || unit["value"].to_s.empty?
            bad << "#{label} [#{([lang] + path).join("/")}] is not translated yet"
          end
        end
        plurals.call(loc, []).each do |present|
          missing = categories[lang] - present
          bad << "#{label} [#{lang}] plural lacks #{missing.join(", ")}" unless missing.empty?
        end
      end
    end
  end

  unless bad.empty?
    warn bad.uniq.map { |b| "  - #{b}" }
    warn
    warn "  Every string needs a translator comment, no entry may be in review, and each required language needs"
    warn "  its translation and every plural category (en/de: one other, cs/sk: one few many other, fr/es: one many other)."
    warn "  Required languages: CATALOG_REQUIRED_LANGUAGES. Rules: docs/agents/testing.md, Localization catalog."
    exit 1
  end
  puts "Every string catalog has a comment on every string, nothing in review, and #{required.join(" ")} complete."
' "$root"
