import { LightningElement, api, wire } from "lwc";
import { getRecord, getRecordNotifyChange } from "lightning/uiRecordApi";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import { NavigationMixin } from "lightning/navigation";

import getWeatherForecast from "@salesforce/apex/WeatherForecastHandler.getWeatherForecast";

export default class WeatherDisplay extends NavigationMixin(LightningElement) {
  @api recordId;
  @api objectApiName;

  // dynamic properties that the admin will define in the App Builder
  @api addressFieldName;
  @api weatherFieldName;

  weatherText = "";
  weatherIcon = "";
  lastCityName = "";

  // dynamic definition of the field to fetch from the record
  get fieldsToFetch() {
    return [`${this.objectApiName}.${this.addressFieldName}`];
  }

  // event handler that is triggered when the record is loaded or updated
  @wire(getRecord, { recordId: "$recordId", fields: "$fieldsToFetch" })
  wiredRecord({ error, data }) {
    if (data) {
      const cityName = data.fields[this.addressFieldName]?.value;

      // only execute the weather pipeline if the city name has changed since the last execution
      if (cityName !== this.lastCityName) {
        this.lastCityName = cityName;
        this.executeWeatherPipeline(cityName);
      }
    } else if (error) {
      this.showToast(
        "Error",
        "Failed to read address field (" + this.addressFieldName + ")",
        "error"
      );
    }
  }

  async executeWeatherPipeline(cityName) {
    try {
      // when the address field is empty, we want to clear the weather field
      const isCityEmpty = !cityName;

      if (isCityEmpty) {
        this.lastCityName = "";
        this.weatherText = "Address field is empty.";
        this.weatherIcon = "🌤️";
      }

      // backend method getWeatherForecast handles the DB update even when the city is empty
      const result = await getWeatherForecast({
        recordId: this.recordId,
        cityName: cityName,
        apiName: this.weatherFieldName
      });

      if (!isCityEmpty) {
        this.weatherText = result?.forecastText || "Weather data unavailable.";
        const iconName = (result?.iconName || "").toLowerCase();

        if (iconName.includes("sunny")) {
          this.weatherIcon = "☀️";
        } else if (iconName.includes("cloudy")) {
          this.weatherIcon = "☁️";
        } else if (iconName.includes("rain")) {
          this.weatherIcon = "🌧️";
        } else if (iconName.includes("snow")) {
          this.weatherIcon = "❄️";
        } else {
          this.weatherIcon = "🌤️"; // default
        }
      }

      // page refresh is not available in LWC, but we can use getRecordNotifyChange to notify the record change and refresh the UI
      await getRecordNotifyChange([{ recordId: this.recordId }]);
    } catch (error) {
      this.showToast(
        "Weather Integration Failed",
        error.body?.message,
        "error"
      );
    }
  }

  // utility method to show toast messages
  showToast(title, message, variant) {
    this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
  }
}
