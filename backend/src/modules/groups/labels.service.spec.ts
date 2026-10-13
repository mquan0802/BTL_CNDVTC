/* eslint-disable @typescript-eslint/unbound-method */
import { ConflictException, NotFoundException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { GroupEntity } from './entities/group.entity';
import { GroupLabelEntity } from './entities/group-label.entity';
import { GroupLabelMapEntity } from './entities/group-label-map.entity';
import { GroupsService } from './groups.service';
import { LabelsService } from './labels.service';

describe('LabelsService', () => {
  let service: LabelsService;
  let labels: jest.Mocked<Repository<GroupLabelEntity>>;
  let mappings: jest.Mocked<Repository<GroupLabelMapEntity>>;
  let groups: jest.Mocked<Pick<GroupsService, 'assertGroupWritable' | 'findGroupOrThrow'>>;

  beforeEach(() => {
    labels = {
      create: jest.fn((data: Partial<GroupLabelEntity>) => Object.assign(new GroupLabelEntity(), data)),
      find: jest.fn().mockResolvedValue([]),
      findOne: jest.fn().mockResolvedValue(null),
      save: jest.fn(),
      delete: jest.fn()
    } as unknown as jest.Mocked<Repository<GroupLabelEntity>>;
    mappings = {
      upsert: jest.fn(),
      delete: jest.fn()
    } as unknown as jest.Mocked<Repository<GroupLabelMapEntity>>;
    groups = {
      assertGroupWritable: jest.fn().mockResolvedValue(undefined),
      findGroupOrThrow: jest.fn().mockResolvedValue(new GroupEntity())
    };
    service = new LabelsService(labels, mappings, groups as unknown as GroupsService);
  });

  it('lists labels scoped to their owner', async () => {
    await service.listLabels('user-a');

    expect(labels.find).toHaveBeenCalledWith({
      where: { ownerId: 'user-a' },
      order: { createdAt: 'ASC' }
    });
  });

  it('does not allow another user to update or delete a label', async () => {
    labels.findOne.mockResolvedValue(null);

    await expect(service.updateLabel('user-b', 'label-a', { title: 'Changed' })).rejects.toThrow(NotFoundException);
    await expect(service.deleteLabel('user-b', 'label-a')).rejects.toThrow(NotFoundException);
    expect(labels.save).not.toHaveBeenCalled();
    expect(labels.delete).not.toHaveBeenCalled();
  });

  it('rejects duplicate titles belonging to the same user', async () => {
    labels.findOne.mockResolvedValue(Object.assign(new GroupLabelEntity(), { id: 'existing-label' }));

    await expect(service.createLabel('user-a', { title: 'Du lịch' })).rejects.toThrow(ConflictException);
    expect(labels.save).not.toHaveBeenCalled();
  });

  it('only lets the label owner attach their label to a group', async () => {
    labels.findOne.mockResolvedValue(null);

    await expect(service.addLabelToGroup('user-b', 'group-1', 'label-a')).rejects.toThrow(NotFoundException);
    expect(groups.findGroupOrThrow).not.toHaveBeenCalled();
    expect(mappings.upsert).not.toHaveBeenCalled();
  });

  it('still attaches and detaches a personal label on an archived group', async () => {
    const label = Object.assign(new GroupLabelEntity(), { id: 'label-a', ownerId: 'user-a' });
    labels.findOne.mockResolvedValue(label);

    await service.addLabelToGroup('user-a', 'group-1', 'label-a');
    await service.removeLabelFromGroup('user-a', 'group-1', 'label-a');

    expect(groups.assertGroupWritable).not.toHaveBeenCalled();
    expect(mappings.delete).toHaveBeenCalledWith({ groupLabelId: 'label-a', groupId: 'group-1' });
  });

  it('adds a personal label to a group with a conflict-safe upsert', async () => {
    const label = Object.assign(new GroupLabelEntity(), { id: 'label-a', ownerId: 'user-a' });
    labels.findOne.mockResolvedValue(label);

    await expect(service.addLabelToGroup('user-a', 'group-1', 'label-a')).resolves.toBe(label);
    expect(mappings.upsert).toHaveBeenCalledWith({ groupLabelId: 'label-a', groupId: 'group-1' }, [
      'groupLabelId',
      'groupId'
    ]);
  });

  it('deletes only the label record and its linked group mappings', async () => {
    labels.findOne.mockResolvedValue(Object.assign(new GroupLabelEntity(), { id: 'label-a', ownerId: 'user-a' }));
    labels.delete.mockResolvedValue({ affected: 1, raw: [] });

    await service.deleteLabel('user-a', 'label-a');

    expect(labels.delete).toHaveBeenCalledWith({ id: 'label-a', ownerId: 'user-a' });
    expect(mappings.delete).not.toHaveBeenCalled();
  });
});
