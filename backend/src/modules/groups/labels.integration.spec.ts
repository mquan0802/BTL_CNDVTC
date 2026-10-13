import { NotFoundException } from '@nestjs/common';
import { DataSource } from 'typeorm';
import { GroupEntity } from './entities/group.entity';
import { GroupLabelEntity } from './entities/group-label.entity';
import { GroupLabelMapEntity } from './entities/group-label-map.entity';
import { LabelsService } from './labels.service';
import { createIntegrationModule, seedGroup } from 'src/test-support/integration-module';
import { TestingModule } from '@nestjs/testing';

describe('Group labels — kiểm thử tích hợp (Postgres thật)', () => {
  let moduleRef: TestingModule;
  let dataSource: DataSource;
  let labels: LabelsService;

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    dataSource = moduleRef.get(DataSource);
    labels = moduleRef.get(LabelsService);
  });

  afterAll(async () => {
    await moduleRef.close();
  });

  it('isolates labels by owner, allows separate labels on one group, and preserves group on label deletion', async () => {
    const group = await seedGroup(dataSource, 2);
    const [userA, userB] = group.userIds;
    const labelA = await labels.createLabel(userA, { title: `A-${group.groupId}` });
    const labelB = await labels.createLabel(userB, { title: `B-${group.groupId}` });

    expect(await labels.listLabels(userA)).toEqual([expect.objectContaining({ id: labelA.id })]);
    expect(await labels.listLabels(userB)).toEqual([expect.objectContaining({ id: labelB.id })]);

    await labels.addLabelToGroup(userA, group.groupId, labelA.id);
    await labels.addLabelToGroup(userB, group.groupId, labelB.id);

    await expect(labels.updateLabel(userA, labelB.id, { title: 'Unauthorized' })).rejects.toThrow(NotFoundException);
    await expect(labels.deleteLabel(userA, labelB.id)).rejects.toThrow(NotFoundException);

    const mappingRepo = dataSource.getRepository(GroupLabelMapEntity);
    expect(await mappingRepo.countBy({ groupId: group.groupId })).toBe(2);
    await labels.deleteLabel(userA, labelA.id);

    expect(await mappingRepo.countBy({ groupId: group.groupId })).toBe(1);
    expect(await mappingRepo.findOneBy({ groupId: group.groupId, groupLabelId: labelB.id })).not.toBeNull();
    await expect(dataSource.getRepository(GroupEntity).findOneByOrFail({ id: group.groupId })).resolves.toBeInstanceOf(
      GroupEntity
    );
    await expect(dataSource.getRepository(GroupLabelEntity).findOneBy({ id: labelA.id })).resolves.toBeNull();
  });
});
