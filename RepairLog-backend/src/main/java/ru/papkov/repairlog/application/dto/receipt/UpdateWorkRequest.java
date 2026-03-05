package ru.papkov.repairlog.application.dto.receipt;

import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;

import java.math.BigDecimal;

/**
 * Запрос на обновление работы.
 *
 * @author aim-41tt
 */
public class UpdateWorkRequest {

    @NotBlank(message = "Описание работы обязательно")
    private String description;

    @NotNull(message = "Стоимость обязательна")
    @DecimalMin(value = "0.00", message = "Стоимость не может быть отрицательной")
    private BigDecimal price;

    public UpdateWorkRequest() {}

    public String getDescription() { return description; }
    public void setDescription(String description) { this.description = description; }

    public BigDecimal getPrice() { return price; }
    public void setPrice(BigDecimal price) { this.price = price; }
}