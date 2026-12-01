import { Module } from '@nestjs/common'
import { TypeOrmModule } from '@nestjs/typeorm'
import { AuthController } from './auth.controller'
import { AdminAuthService } from './admin-auth.service'
import { AdminAccount } from './admin-account.entity'

@Module({
  imports: process.env.USE_IN_MEMORY_DATA === 'true' ? [] : [TypeOrmModule.forFeature([AdminAccount])],
  controllers: [AuthController],
  providers: [AdminAuthService],
  exports: [AdminAuthService],
})
export class AuthModule {}
