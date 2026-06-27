public with sharing class WeatherForecastHandler {
  public WeatherForecastHandler() {
  }

  // Helper method to make HTTP GET requests
  static HttpResponse getHttpResponse(String endpointUrl) {
    Http http = new Http();
    HttpRequest request = new HttpRequest();
    request.setEndpoint(endpointUrl);
    request.setMethod('GET');
    HttpResponse response = http.send(request);
    return response;
  }

  private class Coordinates {
    public Double lat;
    public Double lon;

    public Coordinates(Double lat, Double lon) {
      this.lat = lat;
      this.lon = lon;
    }
  }

  static Coordinates getLocationCoordinates(String cityName) {
    // call the external weather API to get the coordinates for the given cityName

    // since the API i'm using here (OpenWeatherMap) requires an API key, you need to sign up for a free account and get your own API key.
    // for the purpose of this example, I'm using a placeholder API key.
    String apiKey = '13c39f533fa688589044e3ff5b66ee26';
    String encodedCity = EncodingUtil.urlEncode(cityName, 'UTF-8'); // Encode the city name to handle spaces and special characters
    String coordinatesUrl =
      'http://api.openweathermap.org/geo/1.0/direct?q=' +
      encodedCity +
      '&limit=1&appid=' +
      apiKey;

    HttpResponse response = getHttpResponse(coordinatesUrl);
    if (response.getStatusCode() != 200) {
      throw new AuraHandledException(
        'Error fetching coordinates for ' +
          cityName +
          ': ' +
          response.getStatus()
      );
    }

    // request succeeded, extract the coordinates from the response
    List<Object> coordinatesResponse = (List<Object>) JSON.deserializeUntyped(
      response.getBody()
    );
    if (coordinatesResponse.isEmpty()) {
      throw new AuraHandledException(
        'No coordinates found for ' + cityName + '.'
      );
    }

    Map<String, Object> coordinates = (Map<String, Object>) coordinatesResponse[0];
    Double lat = (Double) coordinates.get('lat');
    Double lon = (Double) coordinates.get('lon');
    return new Coordinates(lat, lon);
  }

  private class ForecastData {
    public List<Object> temperatures;
    public List<Object> weatherCodes;

    public ForecastData(List<Object> temperatures, List<Object> weatherCodes) {
      this.temperatures = temperatures;
      this.weatherCodes = weatherCodes;
    }
  }

  static ForecastData getForecastByCoordinates(
    Double lat,
    Double lon,
    Integer days,
    String cityName
  ) {
    // Call the external weather API to get the forecast for the specified coordinates
    String forecastUrl =
      'https://api.open-meteo.com/v1/forecast?latitude=' +
      lat +
      '&longitude=' +
      lon +
      '&forecast_days=' +
      days +
      '&daily=temperature_2m_max,weather_code';
    HttpResponse response = getHttpResponse(forecastUrl);
    if (response.getStatusCode() != 200) {
      throw new AuraHandledException(
        'Error fetching weather forecast for ' +
          cityName +
          ': ' +
          response.getStatus()
      );
    }

    // extract the maximum temperature from the forecast response
    Map<String, Object> forecastResponse = (Map<String, Object>) JSON.deserializeUntyped(
      response.getBody()
    );
    Map<String, Object> dailyForecast = (Map<String, Object>) forecastResponse.get(
      'daily'
    );
    List<Object> temperatures = (List<Object>) dailyForecast.get(
      'temperature_2m_max'
    );
    List<Object> weatherCodes = (List<Object>) dailyForecast.get(
      'weather_code'
    );
    if (
      temperatures == null ||
      temperatures.isEmpty() ||
      weatherCodes == null ||
      weatherCodes.isEmpty()
    ) {
      throw new AuraHandledException(
        'No temperature or weather data available for ' + cityName + '.'
      );
    }

    return new ForecastData(temperatures, weatherCodes);
  }

  // Helper class (Wrapper) to return both text and icon to LWC
  public class WeatherResult {
    @AuraEnabled
    public String forecastText { get; set; }
    @AuraEnabled
    public String iconName { get; set; }

    public WeatherResult(String text, String icon) {
      this.forecastText = text;
      this.iconName = icon;
    }
  }

  @AuraEnabled
  public static WeatherResult getWeatherForecast(
    String recordId,
    String cityName,
    String apiName
  ) {
    // Call the external weather APIs to get the forecast for the specified city

    try {
      // create a dynamic SObject based on the record ID to update the specified field
      Id recId = Id.valueOf(recordId);
      SObject recordToUpdate = recId.getSObjectType().newSObject(recId);

      String forecastMessage = 'forecast not available'; // default message in case of error or no data
      String forecastIcon = 'utility:info'; // default icon in case of error or no data
      if (cityName != null && !String.isBlank(cityName)) {
        // first get the coordinates of the city using the OpenWeatherMap API
        Coordinates coords = getLocationCoordinates(cityName);

        // get the weather forecast (1 day) using the coordinates
        ForecastData forecast = getForecastByCoordinates(
          coords.lat,
          coords.lon,
          1,
          cityName
        );
        forecastIcon = determineIconByCode(
          Integer.valueOf(forecast.weatherCodes[0])
        );

        // set the forecast text in the field specified by the admin
        forecastMessage =
          'Tomorrow\'s high in ' +
          cityName +
          ': ' +
          Double.valueOf(forecast.temperatures[0].toString()) +
          '°C';
      }
      recordToUpdate.put(apiName, forecastMessage);

      // perform the update in the database
      update recordToUpdate;

      return new WeatherResult(forecastMessage, forecastIcon);
    } catch (Exception e) {
      throw new AuraHandledException(
        'An error occurred while getting weather forecast for ' +
          cityName +
          ': ' +
          e.getMessage()
      );
    }
  }

  static String determineIconByCode(Integer code) {
    // map weather codes to Salesforce Lightning Design System (SLDS) utility icons according to the following mapping:
    // https://open-meteo.com/en/docs#weather_variable_documentation
    if (code == 0) {
      return 'utility:sunny';
    }
    if (code >= 1 && code <= 3) {
      return 'utility:cloudy';
    }
    if (code == 45 || code == 48) {
      return 'utility:wind';
    }
    if (
      (code >= 51 &&
      code <= 55) ||
      (code >= 61 &&
      code <= 65) ||
      (code >= 80 &&
      code <= 82)
    ) {
      return 'utility:rain';
    }
    if ((code >= 71 && code <= 75) || code == 77 || code == 85 || code == 86) {
      return 'utility:frozen';
    }
    if (code == 95 || code == 96 || code == 99) {
      return 'utility:thunder';
    }

    return 'utility:info';
  }
}
