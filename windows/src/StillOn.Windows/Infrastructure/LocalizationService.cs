using System.Globalization;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Markup.Xaml;

namespace StillOn.Infrastructure;

/// <summary>
/// Language dictionaries are Avalonia resource dictionaries, so switching the
/// language updates every DynamicResource in place without rebuilding windows.
/// </summary>
public sealed class LocalizationService
{
    private ResourceDictionary? _current;

    public string Language { get; private set; } = "system";

    public event EventHandler? Changed;

    public string Code => Language switch
    {
        "en" => "en",
        "es" => "es",
        _ => CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "es" ? "es" : "en"
    };

    public void Apply(string language)
    {
        Language = Normalize(language);
        var code = Code;
        CultureInfo.CurrentUICulture = CultureInfo.GetCultureInfo(code);
        CultureInfo.CurrentCulture = CultureInfo.GetCultureInfo(code);

        var application = Application.Current;
        if (application is null) return;

        try
        {
            if (_current is not null)
                application.Resources.MergedDictionaries.Remove(_current);

            var uri = new Uri($"avares://StillOn/Resources/Lang.{code}.axaml");
            if (AvaloniaXamlLoader.Load(uri) is ResourceDictionary dictionary)
            {
                application.Resources.MergedDictionaries.Add(dictionary);
                _current = dictionary;
            }
        }
        catch
        {
            // A missing dictionary must not prevent the app from starting.
        }

        Changed?.Invoke(this, EventArgs.Empty);
    }

    public string Get(string key)
    {
        var application = Application.Current;
        if (application is not null && application.TryFindResource(key, out var value) && value is not null)
            return value.ToString() ?? key;
        return key;
    }

    public string Format(string key, params object[] arguments)
    {
        try
        {
            return string.Format(CultureInfo.CurrentCulture, Get(key), arguments);
        }
        catch
        {
            return Get(key);
        }
    }

    private static string Normalize(string language) => language switch
    {
        "en" => "en",
        "es" => "es",
        _ => "system"
    };
}
