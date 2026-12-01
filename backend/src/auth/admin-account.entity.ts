import { Column, CreateDateColumn, Entity, PrimaryColumn, UpdateDateColumn } from 'typeorm'

@Entity({ name: 'admin_accounts' })
export class AdminAccount {
  @PrimaryColumn({ type: 'smallint', default: 1 })
  id = 1

  @Column({ length: 100, unique: true })
  username!: string

  @Column({ type: 'varchar', length: 254 })
  email!: string

  @Column({ name: 'password_hash', type: 'text', select: false })
  passwordHash!: string

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt!: Date

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt!: Date
}
