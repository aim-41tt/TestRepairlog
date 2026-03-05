package ru.papkov.repairlog.application.dto.receipt;

import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;

import java.math.BigDecimal;

/**
 * Запрос на добавление запчасти в чек.
 * Если workId указан — запчасть привязывается к работе.
 * Если workId == null — запчасть привязывается напрямую к чеку.
 *
 * @author aim-41tt
 */
public class AddPartRequest {

    @NotNull(message = "ID складской позиции обязателен")
    private Long inventoryItemId;

    @NotNull(message = "Количество обязательно")
    @Min(value = 1, message = "Количество должно быть не менее 1")
    private Integer quantity;

    @NotNull(message = "Цена обязательна")
    @DecimalMin(value = "0.01", message = "Цена должна быть больше 0")
    private BigDecimal price;

    /** ID работы (опционально). Если null — запчасть без работы. */
    private Long workId;

    public AddPartRequest() {}

    public Long getInventoryItemId() { return inventoryItemId; }
    public void setInventoryItemId(Long inventoryItemId) { this.inventoryItemId = inventoryItemId; }

    public Integer getQuantity() { return quantity; }
    public void setQuantity(Integer quantity) { this.quantity = quantity; }

    public BigDecimal getPrice() { return price; }
    public void setPrice(BigDecimal price) { this.price = price; }

    public Long getWorkId() { return workId; }
    public void setWorkId(Long workId) { this.workId = workId; }
}