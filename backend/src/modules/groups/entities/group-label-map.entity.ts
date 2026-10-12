import { CreateDateColumn, Entity, PrimaryColumn } from 'typeorm';

@Entity('group_label_map')
export class GroupLabelMapEntity {
  @PrimaryColumn({ name: 'group_label_id', type: 'uuid' })
  groupLabelId: string;

  @PrimaryColumn({ name: 'group_id', type: 'uuid' })
  groupId: string;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}
