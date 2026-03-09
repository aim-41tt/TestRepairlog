package ru.papkov.repairlog.application.mapper;

import org.mapstruct.Mapper;
import org.mapstruct.Mapping;
import org.mapstruct.NullValuePropertyMappingStrategy;
import ru.papkov.repairlog.application.dto.receipt.ReceiptResponse;
import ru.papkov.repairlog.domain.model.Receipt;
import ru.papkov.repairlog.domain.model.ReceiptPayment;
import ru.papkov.repairlog.domain.model.RepairWork;
import ru.papkov.repairlog.domain.model.RepairWorkItem;

import java.util.List;

/**
 * MapStruct маппер для сущности {@link Receipt}.
 * <p>
 * Не маппит списки works/payments из entity (они хранятся в отдельных таблицах) —
 * контроллер/сервис должны заполнить их отдельными вызовами с использованием
 * {@link #toWorkResponse(RepairWork)} / {@link #toPaymentResponse(ReceiptPayment)}.
 * </p>
 *
 * @author aim-41tt
 */
@Mapper(componentModel = "spring",
        nullValuePropertyMappingStrategy = NullValuePropertyMappingStrategy.IGNORE)
public interface ReceiptMapper {

    /**
     * Конвертирует entity {@link Receipt} в {@link ReceiptResponse}.
     * Поля works/payments устанавливаются контроллером отдельно.
     */
	@Mapping(target = "repairOrderId", source = "repairOrder.id")
    @Mapping(target = "orderNumber", source = "repairOrder.orderNumber")
    @Mapping(target = "paymentStatus", expression = "java(receipt.getPaymentStatus() != null ? receipt.getPaymentStatus().name() : null)")
    @Mapping(target = "locked", source = "locked")
    @Mapping(target = "taxRateId", source = "taxRate.id")
    @Mapping(target = "taxRateName", source = "taxRate.name")
    @Mapping(target = "taxPercent", source = "taxRate.percent")
    @Mapping(target = "discountTypeId", source = "discountType.id")
    @Mapping(target = "discountTypeName", source = "discountType.name")
    @Mapping(target = "discountPercent", source = "discountType.percent")
    @Mapping(target = "discountFixedAmount", source = "discountType.fixedAmount")
    @Mapping(target = "works", ignore = true)
    @Mapping(target = "payments", ignore = true)
    @Mapping(target = "parts", ignore = true)
    ReceiptResponse toResponse(Receipt receipt);
	
    @Mapping(target = "employeeName", expression = "java(work.getEmployee() != null ? work.getEmployee().getFullName() : null)")
    @Mapping(target = "parts", ignore = true)
    ReceiptResponse.RepairWorkResponse toWorkResponse(RepairWork work);

    List<ReceiptResponse.RepairWorkResponse> toWorkResponseList(List<RepairWork> works);

    @Mapping(target = "paymentMethod", expression = "java(payment.getPaymentMethod() != null ? payment.getPaymentMethod().name() : null)")
    @Mapping(target = "acceptedByName", expression = "java(payment.getAcceptedBy() != null ? payment.getAcceptedBy().getFullName() : null)")
    ReceiptResponse.PaymentResponse toPaymentResponse(ReceiptPayment payment);

    List<ReceiptResponse.PaymentResponse> toPaymentResponseList(List<ReceiptPayment> payments);

    /**
     * Конвертирует {@link RepairWorkItem} в вложенный DTO запчасти.
     */
    @Mapping(target = "id", source = "id")
    @Mapping(target = "inventoryItemId", source = "inventoryItem.id")
    @Mapping(target = "itemName", source = "inventoryItem.name")
    @Mapping(target = "workId", source = "repairWork.id")
    @Mapping(target = "workDescription", source = "repairWork.description")
    ReceiptResponse.PartResponse toPartResponse(RepairWorkItem item);

    List<ReceiptResponse.PartResponse> toPartResponseList(List<RepairWorkItem> items);
}