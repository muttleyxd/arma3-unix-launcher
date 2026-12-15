#include "mod.hpp"

#include <cctype>
#include <filesystem>
#include <iostream>
#include <ranges>
#include <regex>
#include <string_view>
#include <vector>

#include <fmt/format.h>
#include <fmt/ostream.h>
#include <spdlog/spdlog.h>

#include "exceptions/directory_not_found.hpp"

#include "fmt_custom_formatters.hpp"
#include "filesystem_utils.hpp"
#include "std_utils.hpp"
#include "string_utils.hpp"

namespace fs = FilesystemUtils;

Mod::Mod(std::filesystem::path const &path) : path_(path)
{
    auto const listing = fs::Ls(path, true);
    if (std::ranges::find(listing, "addons") == listing.end())
        throw DirectoryNotFoundException(path / "addons");

    LoadAllCPP();
    if (!KeyValue.contains("publishedid") || KeyValue["publishedid"] == "0")
        KeyValue["publishedid"] = path.filename();
}

std::string Mod::GetName() const
{
    return GetValueOrReturnDefault("name", "dir", "tooltip", "publishedid", path_.filename());
}

void Mod::LoadAllCPP()
{
    for (auto const &cppfile : fs::Ls(path_))
        if (StringUtils::EndsWith(cppfile, ".cpp"))
            LoadFromText(StdUtils::FileReadAllText(path_ / cppfile), true);
}

void Mod::LoadFromText(std::string const &text, bool append)
{
    if (!append)
        KeyValue.clear();
    ParseCPP(RemoveWhitespacesAndComments(text));
}

bool Mod::IsWorkshopMod(std::filesystem::path const &workshop_path) const
{
    return path_.string().find(workshop_path) != std::string::npos;
}

std::string Mod::RemoveWhitespacesAndComments(std::string const &text)
{
    // Linear-time equivalent of regex_replace(text, R"(\s+(?=([^"]*"[^"]*")*[^"]*$))", ""):
    // drop whitespace that is followed by an even number of quotes (i.e. outside strings).
    // std::regex recurses per character and overflows the stack on large files (e.g. license.cpp).
    std::vector<bool> even_quotes_after(text.size() + 1);
    bool even = true;
    even_quotes_after[text.size()] = true;
    for (size_t i = text.size(); i-- > 0;)
    {
        if (text[i] == '"')
            even = !even;
        even_quotes_after[i] = even;
    }

    std::string result;
    result.reserve(text.size());
    for (size_t i = 0; i < text.size(); ++i)
    {
        bool const is_space = std::isspace(static_cast<unsigned char>(text[i])) != 0;
        if (!(is_space && even_quotes_after[i + 1]))
            result += text[i];
    }
    return result;
}

void Mod::ParseCPP(std::string const &text)
{
    for (auto const &line : StringUtils::Split(text, ";"))
    {
        try
        {
            size_t split_place = line.find('=');
            if (split_place == std::string_view::npos)
                continue;

            size_t value_start = split_place + 1;
            size_t value_end = line.length();
            if (value_start >= value_end)
                continue;
            if (line[value_start] == '"') // Remove quotes
                value_start++;
            if (value_end > 0 && line[value_end - 1] == '"')
                value_end--;

            std::string const key(StringUtils::trim(line.substr(0, split_place)));
            std::string const value(StringUtils::trim(line.substr(value_start, value_end - value_start)));
            KeyValue[key] = value;
        }
        catch (std::exception const &e)
        {
            spdlog::warn("exception while parsing mod '{}', line: '{}', exception message: '{}'", path_, line, e.what());
        }
    }
}
