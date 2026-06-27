import { createElement } from "lwc";
import WeatherDisplay from "c/weatherDisplay";
import getWeatherForecast from "@salesforce/apex/WeatherForecastHandler.getWeatherForecast";

// Mock the Apex method so the unit tests can control success and failure scenarios.
jest.mock(
  "@salesforce/apex/WeatherForecastHandler.getWeatherForecast",
  () => ({ default: jest.fn() }),
  { virtual: true }
);

jest.mock("lightning/uiRecordApi", () => ({
  getRecord: jest.fn(),
  getRecordNotifyChange: jest.fn()
}));

describe("c-weather-display", () => {
  afterEach(() => {
    // Reset the DOM after each test to avoid leaking component state.
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  it("renders fallback text initially", () => {
    // Arrange: create the component with no weather data yet.
    const element = createElement("c-weather-display", { is: WeatherDisplay });

    // Act: append the component to the DOM.
    document.body.appendChild(element);

    // Assert: the default loading/fallback message should appear.
    expect(element.shadowRoot.textContent).toContain(
      "Analyzing location and fetching forecast..."
    );
  });

  it("calls Apex with empty city and shows empty state", async () => {
    // Arrange: mock the Apex method to return an empty result.
    getWeatherForecast.mockResolvedValue({});
    const element = createElement("c-weather-display", { is: WeatherDisplay });
    element.recordId = "001";
    element.objectApiName = "Account";
    element.addressFieldName = "BillingCity";
    element.weatherFieldName = "Weather__c";
    document.body.appendChild(element);
    element.executeWeatherPipeline =
      WeatherDisplay.prototype.executeWeatherPipeline.bind(element);

    // Act: simulate the wire callback with an empty city value.
    WeatherDisplay.prototype.wiredRecord.call(element, {
      data: { fields: { BillingCity: { value: "" } } },
      error: undefined
    });
    await Promise.resolve();

    // Assert: the component should display the empty-address UI after the wired flow runs.
    expect(getWeatherForecast).toHaveBeenCalledWith({
      recordId: "001",
      cityName: "",
      apiName: "Weather__c"
    });
    expect(element.weatherText).toBe("Address field is empty.");
    expect(element.weatherIcon).toBe("🌤️");
  });

  it("maps sunny iconName to ☀️", async () => {
    // Arrange: return a sunny forecast result from the mocked Apex call.
    getWeatherForecast.mockResolvedValue({
      forecastText: "Sunny and warm",
      iconName: "partlySunny"
    });
    const element = createElement("c-weather-display", { is: WeatherDisplay });
    element.recordId = "001";
    element.objectApiName = "Account";
    element.addressFieldName = "BillingCity";
    element.weatherFieldName = "Weather__c";
    document.body.appendChild(element);
    element.executeWeatherPipeline =
      WeatherDisplay.prototype.executeWeatherPipeline.bind(element);

    // Act: simulate the wire callback for a valid city.
    WeatherDisplay.prototype.wiredRecord.call(element, {
      data: { fields: { BillingCity: { value: "Seattle" } } },
      error: undefined
    });
    await Promise.resolve();

    // Assert: the component should render the forecast text and the matching emoji.
    expect(element.weatherText).toBe("Sunny and warm");
    expect(element.weatherIcon).toBe("☀️");
  });
});
