package ru.papkov.repairlog.domain.repository;

import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;
import ru.papkov.repairlog.domain.model.Receipt;
import ru.papkov.repairlog.domain.model.RepairWork;
import ru.papkov.repairlog.domain.model.RepairWorkItem;

import java.util.List;

/**
 * Repository для работы с запчастями в работах и чеках.
 * 
 * @author aim-41tt
 */
@Repository
public interface RepairWorkItemRepository extends JpaRepository<RepairWorkItem, Long> {

    @EntityGraph(attributePaths = {"inventoryItem", "repairWork"})
    List<RepairWorkItem> findByRepairWork(RepairWork repairWork);

    @EntityGraph(attributePaths = {"inventoryItem", "repairWork"})
    List<RepairWorkItem> findByReceipt(Receipt receipt);
}