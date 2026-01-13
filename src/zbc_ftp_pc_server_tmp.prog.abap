*&---------------------------------------------------------------------*
*& Report ZBC_FTP_PC_SERVER
*&---------------------------------------------------------------------*
*&版权所有: 公众号 syjf1976_abap,请勿注释相关文本
*&请关注公众号获取更多实用工具
*&复选 创建新的版本时,需要先隐式增强函数 TRINT_CHECK_LOCKS 开头
*代码如下:
*DATA: p_trk TYPE ko008-trkorr.
*
*IMPORT p_trk = p_trk FROM MEMORY ID 'ZFORCE_SAVE_VERSN'.
*
*IF p_trk IS NOT INITIAL. "如果存在传递的请求号, 则返回一个锁定标记, 和请求号, 并退出后续处理.
*  WE_LOCKFLAG = 'X'.
*  WE_TLOCK-TRKORR = P_TRK.
*  RETURN.
*ENDIF.
*&---------------------------------------------------------------------*
REPORT zbc_ftp_pc_server.

* INCLUDE ZLSTRDTOP_TMP_BSD.
INCLUDE zlstrdtop_tmp.
SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME TITLE TEXT-001.
PARAMETERS: p_path(128) DEFAULT 'D:\'.
PARAMETERS: p_trk  LIKE ko008-trkorr.                "传输请求
PARAMETERS: p_test AS CHECKBOX DEFAULT 'X'.          "上传测试:上传的文件放入/usr/sap/trans/tmp
PARAMETERS: p_in   RADIOBUTTON GROUP ra1,             "把请求上传到应用服务器上
            p_out  RADIOBUTTON GROUP ra1 DEFAULT 'X', "从文件服务器上获取请求
            p_chk  RADIOBUTTON GROUP ra1 ,            "检查传输请求在应用服务器
            p_addb RADIOBUTTON GROUP ra1.  "把请求加上导入队列
PARAMETERS:p_comp RADIOBUTTON GROUP ra1.    "比较上传请求中的对象是否在系统中存在
PARAMETERS: p_ver AS CHECKBOX DEFAULT 'X'. "对于系统中已经存在的对象创建新的版本(使用当前导入的请求号)
PARAMETERS: p_exe  RADIOBUTTON GROUP ra1.


SELECTION-SCREEN END OF BLOCK b1.
SELECTION-SCREEN COMMENT 1(70) comm100.
*SELECTION-SCREEN skip.
SELECTION-SCREEN COMMENT /1(70) comm101.
*SELECTION-SCREEN COMMENT /1(70) comm102.

*从文件服务器上获取请求,
*
DATA: p_file1 TYPE char70 VALUE '/usr/sap/trans/cofiles/K900622.CD3', "服务器文件
      p_file2 TYPE char70 VALUE 'D:\K900622.CD3'.        "PC文件

DATA: gv_filelength    TYPE i.
DATA: l_orln          TYPE i.
DATA: l_data_tab      LIKE ZRCGREPFILE OCCURS 10 WITH HEADER LINE.
DATA: gv_filename      TYPE string.
DATA: l_auth_filename LIKE authb-filename.
DATA: l_return        TYPE c.
DATA: l_lines         TYPE i.
TYPES: BEGIN OF ty_comp,    "定义导入请求与标准对象对比内表
         in_e071 TYPE flag.
    INCLUDE STRUCTURE e071.
TYPES:
  versn TYPE vrsd-versno, "记录保存的临时版本信息
  END OF ty_comp.
TYPES: ty_comp_tab TYPE TABLE OF ty_comp.
DATA: gt_comp TYPE  ty_comp_tab.

INITIALIZATION.
  comm100 = '版权所有:公众号 syjf1976_abap'. "公众号宣传,请勿注释"
  comm101 = '请关注公众号获取更多实用工具'.
  %_p_path_%_app_%-text = '传输请求所在目录'.
  %_p_trk_%_app_%-text  = '传输请求'.
  %_p_test_%_app_%-text = '上传测试:上传的文件放入/usr/sap/trans/tmp'.
  %_p_in_%_app_%-text   = '把请求上传到应用服务器上'.
  %_p_out_%_app_%-text  = '从应用服务器上获取请求'.
  %_p_chk_%_app_%-text  = '检查传输请求在应用服务器'.
  %_p_addb_%_app_%-text  = '把请求加上导入队列'.
  %_p_comp_%_app_%-text = '比较上传请求中的对象是否在系统中存在'.
  %_p_ver_%_app_%-text = '  创建新的版本,增强函数TRINT_CHECK_LOCKS '.
  %_p_exe_%_app_%-text  = '执行传输请求的导入'.

AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_trk.
  PERFORM show_own_orders. "传输请求搜索帮助"
  p_trk = ko008-trkorr.

AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_path.
  PERFORM help_l_path.   "文件夹搜索帮助"

AT SELECTION-SCREEN.
  PERFORM frm_check_path. "检查文件夹是否存在"

START-OF-SELECTION.

  CASE 'X'.
    WHEN p_out. "传输请求输出到指定目录"
      PERFORM frm_out.

    WHEN p_in. "从执行目录导入传输请求到应用服务器"
      PERFORM frm_in.

    WHEN p_chk. "检查传输请求在应用服务器是否存在.
      PERFORM frm_chk_file.
    WHEN p_addb. "把请求加上导入队列
      PERFORM frm_add_tp_command.
      PERFORM frm_exe_change_request USING p_trk '1'.
    WHEN p_comp. "比较上传请求中的对象是否在系统中存在
      PERFORM frm_comp.
      IF p_ver = 'X'.
        PERFORM frm_ver. "对于存在的对象,创建新的版本.
      ENDIF.
      PERFORM frm_comp_alv.
    WHEN p_exe. "执行传输请求的导入过程
*      PERFORM frm_add_tp_command.
      PERFORM frm_exe_change_request USING p_trk '2'.
  ENDCASE.

  INCLUDE lstrdf30.
*&---------------------------------------------------------------------*
*&      Form  GET_FILE_FROM_APPL
*&---------------------------------------------------------------------*
*       text
*----------------------------------------------------------------------*
*      -->P_L_DATA_TAB  text
*      -->P_I_FILE_APPL  text
*      <--P_L_ORLN  text
*      <--P_L_LINES  text
*----------------------------------------------------------------------*
FORM get_file_from_appl  TABLES  e_ZRCGREPFILE_tab STRUCTURE ZRCGREPFILE
                         USING    i_file
                         CHANGING e_file_size
                                  e_lines.

* lokal data -----------------------------------------------------------
* Begin Correction 23.11.2010 1505368 ********************
  DATA: l_log_filename TYPE fileintern,
        l_stack_tab    TYPE sys_callst,
        l_stack_wa     TYPE sys_calls.
* End Correction 23.11.2010 1505368 **********************

  DATA : l_len LIKE sy-tabix.
  DATA : gv_filename LIKE  authb-filename.
* Begin Correction 20.11.2005 899632 *******************
  DATA l_subrc LIKE sy-subrc.
* End Correction 20.11.2005 899632 *********************


* function body --------------------------------------------------------

* assign value
  gv_filename = i_file.

* check the authority for file
  CALL FUNCTION 'AUTHORITY_CHECK_DATASET'
    EXPORTING
*     PROGRAM          =
      activity         = sabc_act_read
* Authority Check allows right now only 60 Character
      filename         = gv_filename(60)
    EXCEPTIONS
      no_authority     = 1
      activity_unknown = 2
      OTHERS           = 3.
  IF sy-subrc <> 0.
    RAISE no_permission.
  ENDIF.

* End Correction 10.02.2011 1552798  ********************
* End Correction 24.09.2010 1505368 ********************

* read the raw-file from the appl.server
* Begin Correction 20.11.2005 899632 *******************
  CLEAR l_subrc.
  CATCH SYSTEM-EXCEPTIONS open_dataset_no_authority = 1
                          dataset_too_many_files = 2
                          OTHERS = 4.
    OPEN DATASET i_file FOR INPUT IN BINARY MODE.
    l_subrc = sy-subrc.
  ENDCATCH.
  IF sy-subrc <> 0 OR
      l_subrc <> 0.
    RAISE open_failed.
  ENDIF.
* End Correction 20.11.2005 899632 *********************

* Begin Correction 21.03.2005 816266 *******************
  CATCH SYSTEM-EXCEPTIONS dataset_read_error = 11
                          OTHERS = 12.
    DO.
      CLEAR l_len.
      CLEAR e_ZRCGREPFILE_tab.
      READ DATASET i_file INTO e_ZRCGREPFILE_tab-orblk LENGTH l_len.
      IF sy-subrc <> 0.
* Begin Correction 20.11.2005 899632 *******************
        IF l_len > 0.
* End Correction 20.11.2005 899632 *********************
          e_file_size = e_file_size + l_len.
          APPEND e_ZRCGREPFILE_tab.
        ENDIF.
        EXIT.
      ENDIF.
      e_file_size = e_file_size + l_len.
      APPEND e_ZRCGREPFILE_tab.
    ENDDO.
  ENDCATCH.
  IF sy-subrc > 10.
    RAISE read_error.
  ENDIF.
* End Correction 31.03.2005 816266 *********************

  DESCRIBE TABLE e_ZRCGREPFILE_tab LINES e_lines.

* Begin Correction 20.11.2005 899632 *******************
  CATCH SYSTEM-EXCEPTIONS dataset_cant_close = 1
                          OTHERS = 4.
    CLOSE DATASET i_file.
  ENDCATCH.
  IF NOT sy-subrc IS INITIAL.
*  but there wasn't any error at the reading of the data
  ENDIF.
* End Correction 20.11.2005 899632 *********************



ENDFORM.

FORM put_file_to_appl  TABLES  i_ZRCGREPFILE_tab STRUCTURE ZRCGREPFILE
                         USING    i_file
                         CHANGING i_file_size
                                  i_lines.
  DATA  lg_max_len TYPE i  VALUE 2550.
  DATA l_len TYPE i.
  DATA l_all_lines_len TYPE i.
* Begin Correction 23.11.2010 1505368 ********************
  DATA: l_log_filename TYPE fileintern,
        l_stack_tab    TYPE sys_callst,
        l_stack_wa     TYPE sys_calls.
* End Correction 23.11.2010 1505368 **********************
  DATA l_diff_len TYPE i.
  DATA gv_filename LIKE  authb-filename.
* Begin Correction 20.11.2005 899632 *******************
  DATA l_subrc LIKE sy-subrc.
* End Correction 20.11.2005 899632 *********************

* function body --------------------------------------------------------
* init
  gv_filename = i_file.

* check the authority for file
  CALL FUNCTION 'AUTHORITY_CHECK_DATASET'
    EXPORTING
*     PROGRAM          =
      activity         = sabc_act_write
* Authority Check allows right now only 60 Character
      filename         = gv_filename(60)
    EXCEPTIONS
      no_authority     = 1
      activity_unknown = 2
      OTHERS           = 3.
  IF sy-subrc <> 0.
    RAISE no_permission.
  ENDIF.

* Begin Correction 24.09.2010 1505368 ********************


* Begin Correction 10.02.2011 1552798  ********************
* validate physical filename against logical filename

* End Correction 10.02.2011 1552798  ********************
* End Correction 24.09.2010 1505368 ********************

* check if file exists if we arn't allowed to overwrite file
*  IF I_FILE_OVERWRITE = FALSE.
** Begin Correction 20.11.2005 899632 *******************
*    CLEAR L_SUBRC.
*    CATCH SYSTEM-EXCEPTIONS OPEN_DATASET_NO_AUTHORITY = 1
*                            DATASET_TOO_MANY_FILES = 2
*                            OTHERS = 4.
*      OPEN DATASET I_FILE FOR INPUT IN BINARY MODE.
*      L_SUBRC = SY-SUBRC.
*    ENDCATCH.
*    IF L_SUBRC <> 0.
**     nothing
*    ELSE.
*      CATCH SYSTEM-EXCEPTIONS OTHERS = 4.
*        CLOSE DATASET I_FILE.
*      ENDCATCH.
*      RAISE AP_FILE_EXISTS.
*    ENDIF.
*    CATCH SYSTEM-EXCEPTIONS OTHERS = 4.
*      CLOSE DATASET I_FILE.
*    ENDCATCH.
** End Correction 20.11.2005 899632 *********************
*  ENDIF.

* open dataset for writing
* Begin Correction 20.11.2005 899632 *******************
  CLEAR l_subrc.
  CATCH SYSTEM-EXCEPTIONS open_dataset_no_authority = 1
                          dataset_too_many_files = 2
                          OTHERS = 4.
    OPEN DATASET i_file FOR OUTPUT IN BINARY MODE.
    l_subrc = sy-subrc.
  ENDCATCH.
  IF NOT sy-subrc IS INITIAL OR
     NOT  l_subrc IS INITIAL.
    RAISE open_failed.
* End Correction 20.11.2005 899632 *********************
  ELSE.
    l_len = lg_max_len.

*   If no I_FILE_SIZE then I_LINES has to be 0.

    IF i_file_size = 0.
      i_lines = 0.
    ENDIF.

    LOOP AT i_ZRCGREPFILE_tab.
*     last line is shorter perhaps
      IF sy-tabix = i_lines.
        l_all_lines_len = lg_max_len * ( i_lines - 1 ).
        l_diff_len = i_file_size - l_all_lines_len.
        l_len = l_diff_len.
      ENDIF.
*     write data in file
* Begin Correction 20.11.2005 899632 *******************
      CATCH SYSTEM-EXCEPTIONS dataset_write_error = 1
                              OTHERS = 4.
        TRANSFER i_ZRCGREPFILE_tab TO i_file LENGTH l_len.
      ENDCATCH.
* End Correction 20.11.2005 899632 *********************
* Begin Correction 0682669 20.11.2003 **********************************
      IF NOT sy-subrc IS INITIAL.
        RAISE write_failed.
      ENDIF.
* End Correction 0682669 20.11.2003 ************************************

    ENDLOOP.
  ENDIF.

* close the dataset
* Begin Correction 20.11.2005 899632 *******************
  CATCH SYSTEM-EXCEPTIONS dataset_cant_close = 1
                          OTHERS = 4.
    CLOSE DATASET i_file.
  ENDCATCH.
* End Correction 20.11.2005 899632 *********************
* Begin Correction 0682669 20.11.2003 **********************************
  IF NOT sy-subrc IS INITIAL.
    RAISE close_failed.
  ENDIF.

ENDFORM.
*&---------------------------------------------------------------------*
*&      Form  PUT_FILE_TO_PC
*&---------------------------------------------------------------------*
*       text
*----------------------------------------------------------------------*
*      -->P_L_DATA_TAB  text
*      -->P_GV_FILENAME  text
*      -->P_LC_FILEFORMAT_BINARY  text
*      <--P_GV_FILELENGTH  text
*----------------------------------------------------------------------*
FORM put_file_to_pc  TABLES   data_tab STRUCTURE ZRCGREPFILE
                     USING    filename
                              filetype
                     CHANGING filelength.

  CLASS cl_gui_frontend_services DEFINITION LOAD.

  DATA: l_bin_filesize  TYPE i,
        filename_string TYPE string,
        filetype_char10 TYPE char10,
        filelength_int  TYPE i,
        append          TYPE char01.

  DATA: l_separator     TYPE char01.

  DATA: l_subrc        LIKE sy-subrc,
        l_gui_download TYPE tfdir-funcname,
        l_codepage     TYPE abap_encod,
        l_params_tab   LIKE rfc_funint OCCURS 1 WITH HEADER LINE.
  DATA: mode(1).

* Function body -------------------------------------------------------

  filename_string = filename. "type-casting
  filetype_char10 = filetype. "type-casting
  IF mode = 'A'.
    append = 'X'.
  ENDIF.
  l_bin_filesize = filelength. "type-casting

* filetype DAT is not supported any more
  IF filetype_char10 EQ 'DAT'.
    l_separator = 'X'.
    filetype_char10 = 'ASC'.
  ELSE.
    CLEAR l_separator.
  ENDIF.


* check if codepage format is correct
  DATA: codepage(4).
  CASE codepage.
    WHEN 'UTF-16-BE'.
      codepage = '4102'.
    WHEN 'UTF-16-LE'.
      codepage = '4103'.
    WHEN 'UTF-16'.
      codepage = '4102'.
    WHEN 'UTF-8'.
      codepage = '4110'.

  ENDCASE.

  IF codepage CO '0123456789 '.
    l_codepage = codepage.
  ENDIF.

  CALL FUNCTION 'GUI_DOWNLOAD'
    EXPORTING
      bin_filesize            = l_bin_filesize
      filename                = filename_string
      filetype                = filetype_char10
      append                  = append
      write_field_separator   = l_separator
*     HEADER                  = '00'
*     trunc_trailing_blanks   = trunc_blanks
*     col_select              = col_select
*     col_select_mask         = col_selectmask
      codepage                = l_codepage
*     write_bom               = write_bom
*     wk1_n_format            = wk1_n_format
*     wk1_n_size              = wk1_n_size
*     wk1_t_format            = wk1_t_format
*     wk1_t_size              = wk1_t_size
    IMPORTING
      filelength              = filelength_int
    TABLES
      data_tab                = data_tab[]
    EXCEPTIONS
      file_write_error        = 1
      no_batch                = 2
      gui_refuse_filetransfer = 3
      invalid_type            = 4
      no_authority            = 5
      unknown_error           = 6
      header_not_allowed      = 7
      separator_not_allowed   = 8
      filesize_not_allowed    = 9
      header_too_long         = 10
      dp_error_create         = 11
      dp_error_send           = 12
      dp_error_write          = 13
      unknown_dp_error        = 14
      access_denied           = 15
      dp_out_of_memory        = 16
      disk_full               = 17
      dp_timeout              = 18
      file_not_found          = 19
      dataprovider_exception  = 20
      control_flush_error     = 21
      OTHERS                  = 22.
  IF sy-subrc NE 0.
    l_subrc = sy-subrc.
  ENDIF.
  IF l_subrc  = 0.
    filelength = filelength_int. "type-casting
  ELSE.
    CASE sy-subrc.
      WHEN 1.
        RAISE file_write_error.
      WHEN 2.
        RAISE no_batch.
      WHEN 3.
        RAISE gui_refuse_filetransfer.
      WHEN 4.
        RAISE invalid_type .
      WHEN 5.
        RAISE no_authority.
      WHEN 6.
        RAISE unknown_error.
      WHEN 7.
        RAISE header_not_allowed.
      WHEN 8.
        RAISE separator_not_allowed.
      WHEN 9.
        RAISE invalid_filesize.
      WHEN 10.
        RAISE header_too_long.
      WHEN 11.
        RAISE dp_error_create.
      WHEN 12.
        RAISE dp_error_send.
      WHEN 13.
        RAISE dp_error_write.
      WHEN 14.
        RAISE unknown_dp_error.
      WHEN 15.
        RAISE file_write_error.
      WHEN 16.
        RAISE dp_out_of_memory.
      WHEN 17.
        RAISE disk_full.
      WHEN 18.
        RAISE dp_timeout.
      WHEN 19.
        RAISE file_not_found.
      WHEN 20.
        RAISE dataprovider_exception.
      WHEN 21.
        RAISE control_flush_error.
      WHEN 22.
        RAISE not_supported_by_gui.
      WHEN 23.
        RAISE error_no_gui.
      WHEN OTHERS.
        RAISE unknown_error.
    ENDCASE.
  ENDIF.  "sy-subrc = 0

ENDFORM.


FORM get_file_from_pc  TABLES   data_tab STRUCTURE ZRCGREPFILE
                     USING    filename
                              filetype
                     CHANGING filelength.

  CLASS cl_gui_frontend_services DEFINITION LOAD.
  DATA: gv_filename     TYPE string,
        l_filetype      TYPE char10,
        l_header_length TYPE i,
        gv_filelength   TYPE i,
        l_subrc         LIKE sy-subrc.

* Function body ----------------------------------------------------

  CLEAR: filelength, gv_filename, l_filetype,
         l_header_length, gv_filelength, l_subrc.

  gv_filename = filename. "type-casting
  l_filetype = filetype. "type-casting
*  IF headlen IS SUPPLIED AND
*     headlen <> space.
*    l_header_length = headlen. "type-casting
*  ENDIF.

  CALL METHOD cl_gui_frontend_services=>gui_upload
    EXPORTING
      filename                = gv_filename
      filetype                = l_filetype
      header_length           = l_header_length
    IMPORTING
      filelength              = gv_filelength
    CHANGING
      data_tab                = data_tab[]
    EXCEPTIONS
      file_open_error         = 1
      file_read_error         = 2
      no_batch                = 3
      gui_refuse_filetransfer = 4
      invalid_type            = 5
      no_authority            = 6
      unknown_error           = 7
      bad_data_format         = 8
      header_not_allowed      = 9
      separator_not_allowed   = 10
      header_too_long         = 11
      unknown_dp_error        = 12
      access_denied           = 13
      dp_out_of_memory        = 14
      disk_full               = 15
      dp_timeout              = 16
      not_supported_by_gui    = 17
      error_no_gui            = 18
      OTHERS                  = 19.
  l_subrc    = sy-subrc.
  filelength = gv_filelength. "type-casting
  IF l_subrc <> 0.
    CASE l_subrc.
      WHEN 1.      "FILE_OPEN_ERROR
        RAISE file_open_error.
      WHEN 2.      "FILE_READ_ERROR
        RAISE file_read_error.
      WHEN 3.      "NO_BATCH
        RAISE no_batch.
      WHEN 4.      "GUI_REFUSE_FILETRANSFER
        RAISE gui_refuse_filetransfer.
      WHEN 5.      "INVALID_TYPE
        RAISE invalid_type.
      WHEN 6.      "NO_AUTHORITY
        RAISE no_authority.
      WHEN 7.      "UNKNOWN_ERROR
        RAISE unknown_error.
      WHEN 8.      "BAD_DATA_FORMAT
        RAISE bad_data_format.
      WHEN 9.      "HEADER_NOT_ALLOWED
        RAISE header_not_allowed.
      WHEN 10.     "SEPARATOR_NOT_ALLOWED
        RAISE separator_not_allowed.
      WHEN 11.     "HEADER_TOO_LONG
        RAISE header_too_long.
      WHEN 12.     "UNKNOWN_DP_ERROR
        RAISE unknown_dp_error.
      WHEN 13.     "ACCESS_DENIED
        RAISE access_denied.
      WHEN 14.     "DP_OUT_OF_MEMORY
        RAISE dp_out_of_memory.
      WHEN 15.     "DISK_FULL
        RAISE disk_full.
      WHEN 16.     "DP_TIMEOUT
        RAISE dp_timeout.
      WHEN 17.     "NOT_SUPPORTED_BY_GUI
        RAISE not_supported_by_gui.
      WHEN 18.     "ERROR_NO_GUI
        RAISE error_no_gui.
      WHEN OTHERS. "OTHERS
        RAISE unknown_error.
    ENDCASE.
  ENDIF.

ENDFORM.

FORM help_l_path .
  DATA: lv_path TYPE string.
  CALL METHOD cl_gui_frontend_services=>directory_browse
    EXPORTING
      window_title         = '选择目录:'
      initial_folder       = 'D:\'
    CHANGING
      selected_folder      = lv_path
    EXCEPTIONS
      cntl_error           = 1
      error_no_gui         = 2
      not_supported_by_gui = 3
      OTHERS               = 4.

  p_path = lv_path.

ENDFORM.

FORM frm_check_path .
  DATA: lv_path TYPE string.
  DATA:result TYPE abap_bool.
  lv_path = p_path.
  CALL METHOD cl_gui_frontend_services=>directory_exist
    EXPORTING
      directory            = lv_path
    RECEIVING
      result               = result
    EXCEPTIONS
      cntl_error           = 1
      error_no_gui         = 2
      wrong_parameter      = 3
      not_supported_by_gui = 4
      OTHERS               = 5.
  IF result EQ abap_false.
    MESSAGE e001(00) WITH '路径不存在:' lv_path.
  ENDIF.
ENDFORM.
*&---------------------------------------------------------------------*
*& Form FRM_CHK_FILE
*&---------------------------------------------------------------------*
*& text
*&---------------------------------------------------------------------*
*& -->  p1        text
*& <--  p2        text
*&---------------------------------------------------------------------*
FORM frm_chk_file .
*调用服务器命令检查文件
  DATA : t_btcxpm    LIKE btcxpm OCCURS 0,
         lv_addparam LIKE sxpgcolist-parameters.
  p_file1 = '/usr/sap/trans/data/' && 'R'   && p_trk+4(6) && '.' && p_trk(3).
  p_file2 = '/usr/sap/trans/cofiles/' && 'K' && p_trk+4(6) && '.' && p_trk(3).
*p_addparam = '/sap_production/usr/sap/trans/data/zabapftp.sh'.
  CONCATENATE '-l'  p_file1 INTO lv_addparam SEPARATED BY space.
  PERFORM frm_chk_file_do USING lv_addparam.

  CONCATENATE '-l'  p_file2 INTO lv_addparam SEPARATED BY space.
  PERFORM frm_chk_file_do USING lv_addparam.


ENDFORM.
*&---------------------------------------------------------------------*
*& Form FRM_EXE_CHANGE_REQUEST
*&---------------------------------------------------------------------*
*& text
*&---------------------------------------------------------------------*
*& -->  p1        text
*& <--  p2        text
*&---------------------------------------------------------------------*
FORM frm_exe_change_request USING iv_trk iv_step.
  DATA : t_btcxpm    LIKE btcxpm OCCURS 0,
         lv_addparam LIKE sxpgcolist-parameters.
  DATA: lv_prof TYPE string.
  CASE iv_step.
    WHEN '1'.
*0.读取传输参数文件. 从/usr/sap/trans/bin中读取后缀是 _<SID>.FPL的文件
      PERFORM frm_get_tp_profile CHANGING lv_prof.
*1.把请求写入传输请求的导入队列
*addtobuffer S4DK919441 S4D PF=/usr/sap/trans/bin/TP_DOMAIN_S4D.PFL
      CONCATENATE 'addtobuffer' iv_trk sy-sysid lv_prof INTO lv_addparam SEPARATED BY space .
      PERFORM frm_exe_change_request_do USING iv_trk lv_addparam 'T1'.
    WHEN '2'.
* 2.传入请求
*tp import D26K901212 client400 Q26 pf=/usr/sap/trans/bin/TP_DOMAIN_Q26.PFL
      DATA: lv_clnt TYPE string.
      lv_clnt = 'client' && sy-mandt.
      CONCATENATE 'import' iv_trk lv_clnt sy-sysid lv_prof 'u0123689' INTO lv_addparam SEPARATED BY space.
      PERFORM frm_exe_change_request_do USING iv_trk lv_addparam 'T2'.
  ENDCASE.
ENDFORM.
*&---------------------------------------------------------------------*
*& Form FRM_CHK_FILE_DO
*&---------------------------------------------------------------------*
*& text
*&---------------------------------------------------------------------*
*&      --> LV_ADDPARAM
*&---------------------------------------------------------------------*
FORM frm_chk_file_do  USING    iv_addparam.
  DATA : t_btcxpm    LIKE btcxpm OCCURS 0.
  REFRESH t_btcxpm. CLEAR t_btcxpm.

  CALL FUNCTION 'SXPG_CALL_SYSTEM'
    EXPORTING
      commandname                = 'WWI_GET_DIR' "调用的命令需要通过SM49维护
      additional_parameters      = iv_addparam
    TABLES
      exec_protocol              = t_btcxpm
    EXCEPTIONS
      no_permission              = 1
      command_not_found          = 2
      parameters_too_long        = 3
      security_risk              = 4
      wrong_check_call_interface = 5
      program_start_error        = 6
      program_termination_error  = 7
      x_error                    = 8
      parameter_expected         = 9
      too_many_parameters        = 10
      illegal_command            = 11
      OTHERS                     = 12.

  IF sy-subrc <> 0.
    WRITE:/ '检查文件失败:'.
  ELSE.
    LOOP AT t_btcxpm INTO DATA(lw_btcxpm).
      WRITE:/ lw_btcxpm.
    ENDLOOP.
  ENDIF.
ENDFORM.
*&---------------------------------------------------------------------*
*& Form FRM_ADD_TP_COMMAND
*&---------------------------------------------------------------------*
*& text
*&---------------------------------------------------------------------*
*& -->  p1        text
*& <--  p2        text
*&---------------------------------------------------------------------*
FORM frm_add_tp_command .
*添加外部命令,可以直接写入表 SXPGCOSTAB
  DATA: ls_command TYPE sxpgcostab.

  ls_command-name         = 'ZTP'. "命令名
  ls_command-opsystem     = sy-opsys."操作系统
  ls_command-opcommand    = 'tp'."外部程序
  ls_command-parameters   = ''."参数
  ls_command-addpar       = 'X'."允许附加参数
  ls_command-traceon      = "自动记录
  ls_command-createdby    = sy-uname."用户名
  ls_command-createdate   = sy-datum."当前日期
  ls_command-createtime   = sy-uzeit."时间
*ls_command-CHANGEDBY    = "用户名
*ls_command-CHANGEDATE   = "当前日期
*ls_command-CHANGETIME   = "时间
*ls_command-CHECKCALL    = "检查模块
  MODIFY sxpgcostab FROM ls_command.
  COMMIT WORK AND WAIT.
ENDFORM.
*&---------------------------------------------------------------------*
*& Form FRM_EXE_CHANGE_REQUEST_DO
*&---------------------------------------------------------------------*
*& text
*&---------------------------------------------------------------------*
*&      --> IV_TRK
*&---------------------------------------------------------------------*
FORM frm_exe_change_request_do  USING    p_iv_trk iv_addparam iv_step.
*执行外部命令,处理请求
  DATA : t_btcxpm    LIKE btcxpm OCCURS 0.
*         lv_addparam LIKE sxpgcolist-parameters.
  REFRESH t_btcxpm. CLEAR t_btcxpm.

  CALL FUNCTION 'SXPG_CALL_SYSTEM'
    EXPORTING
      commandname                = 'ZTP' "调用的命令需要通过SM49维护
      additional_parameters      = iv_addparam
    TABLES
      exec_protocol              = t_btcxpm
    EXCEPTIONS
      no_permission              = 1
      command_not_found          = 2
      parameters_too_long        = 3
      security_risk              = 4
      wrong_check_call_interface = 5
      program_start_error        = 6
      program_termination_error  = 7
      x_error                    = 8
      parameter_expected         = 9
      too_many_parameters        = 10
      illegal_command            = 11
      OTHERS                     = 12.
  CASE iv_step.
    WHEN 'T1'.
      WRITE:/ '步骤1: 请求添加到导入队列-addtobuffer'.
    WHEN 'T2'.
      WRITE:/ '步骤2:执行请求的导入'.
  ENDCASE.
  IF sy-subrc <> 0.
    WRITE:/ '调用tp命令失败:'.
  ELSE.
    LOOP AT t_btcxpm INTO DATA(lw_btcxpm).
      WRITE:/ lw_btcxpm.
    ENDLOOP.
  ENDIF.
ENDFORM.
*&---------------------------------------------------------------------*
*& Form FRM_GET_TP_PROFILE
*&---------------------------------------------------------------------*
*& text
*&---------------------------------------------------------------------*
*&      <-- LV_PROF
*&---------------------------------------------------------------------*
FORM frm_get_tp_profile  CHANGING cv_prof.
  DATA : t_btcxpm    LIKE btcxpm OCCURS 0,
         lv_addparam LIKE sxpgcolist-parameters.
  REFRESH t_btcxpm. CLEAR t_btcxpm.
  lv_addparam = '-l /usr/sap/trans/bin'.
  CALL FUNCTION 'SXPG_CALL_SYSTEM'
    EXPORTING
      commandname                = 'WWI_GET_DIR' "调用的命令需要通过SM49维护
      additional_parameters      = lv_addparam
    TABLES
      exec_protocol              = t_btcxpm
    EXCEPTIONS
      no_permission              = 1
      command_not_found          = 2
      parameters_too_long        = 3
      security_risk              = 4
      wrong_check_call_interface = 5
      program_start_error        = 6
      program_termination_error  = 7
      x_error                    = 8
      parameter_expected         = 9
      too_many_parameters        = 10
      illegal_command            = 11
      OTHERS                     = 12.

  IF sy-subrc <> 0.
    WRITE:/ '获取参数文件:'.
  ELSE.
    DATA: lv_str(10).
*    lv_str = sy-sysid && '.PFL'.
    lv_str = '.PFL'.
    LOOP AT t_btcxpm INTO DATA(lw_btcxpm).
      FIND lv_str IN lw_btcxpm .
      IF sy-subrc = 0.
        SPLIT lw_btcxpm AT space INTO TABLE DATA(lt_spl).
        LOOP AT lt_spl INTO DATA(lw_spl).
          FIND lv_str IN lw_spl.
          IF sy-subrc = 0.
            cv_prof = 'PF=/usr/sap/trans/bin/' && lw_spl.
            EXIT.
          ENDIF.
        ENDLOOP.
      ENDIF.
    ENDLOOP.
  ENDIF.
ENDFORM.
*&---------------------------------------------------------------------*
*& Form FRM_OUT
*&---------------------------------------------------------------------*
*& text
*&---------------------------------------------------------------------*
*& -->  p1        text
*& <--  p2        text
*&---------------------------------------------------------------------*
FORM frm_out .
*下传COFILE
  p_file1 = '/usr/sap/trans/cofiles/' && 'K' && p_trk+4(6) && '.' && p_trk(3). "服务器文件
  p_file2 =  p_path && '\' && 'K' && p_trk+4(6) && '.'  && p_trk(3).    "本地文件"
**从应用服务器获取文件
  PERFORM get_file_from_appl TABLES l_data_tab
                              USING p_file1
                              CHANGING l_orln l_lines.
  gv_filename   = p_file2.
  gv_filelength = l_orln.
**放到本地目录
  PERFORM put_file_to_pc TABLES l_data_tab
                         USING  gv_filename 'BIN'
                         CHANGING gv_filelength.

  REFRESH l_data_tab.
  CLEAR: l_orln, l_lines.
*下传DATA.
  p_file1 = '/usr/sap/trans/data/' && 'R'   && p_trk+4(6) && '.' && p_trk(3). "服务器文件"
  p_file2 = p_path && '\' && 'R' && p_trk+4(6)  && '.'  &&  p_trk(3).     "本地文件"
**从应用服务器获取文件
  PERFORM get_file_from_appl TABLES l_data_tab
                              USING p_file1
                              CHANGING l_orln l_lines.
  gv_filename   = p_file2.
  gv_filelength = l_orln.
**放到本地目录
  PERFORM put_file_to_pc TABLES l_data_tab
                         USING  gv_filename 'BIN'
                         CHANGING gv_filelength.
ENDFORM.
*&---------------------------------------------------------------------*
*& Form FRM_IN
*&---------------------------------------------------------------------*
*& text
*&---------------------------------------------------------------------*
*& -->  p1        text
*& <--  p2        text
*&---------------------------------------------------------------------*
FORM frm_in .
*上传cofile
  IF p_test = 'X'. "导入到临时目录"
    p_file1 = '/usr/sap/trans/tmp/' && 'K' && p_trk+4(6) && '.' && p_trk(3). "
  ELSE. "导入到正式目录"
    p_file1 = '/usr/sap/trans/cofiles/' && 'K' && p_trk+4(6) && '.' && p_trk(3).
  ENDIF.
  p_file2 = p_path && '\' && 'K' && p_trk+4(6) && '.'  && p_trk(3).

  gv_filename   = p_file2.
*      GV_FILELENGTH = l_orln.
**从本地获取文件
  PERFORM get_file_from_pc TABLES l_data_tab
                         USING  gv_filename 'BIN'
                         CHANGING gv_filelength.
  l_orln = gv_filelength.
* count lines in rawdata table
  DESCRIBE TABLE l_data_tab LINES l_lines.
**上传到服务器
  PERFORM put_file_to_appl TABLES l_data_tab
                              USING p_file1
                              CHANGING l_orln l_lines.
  REFRESH l_data_tab.

*上传DATA.
  IF p_test = 'X'.
    p_file1 = '/usr/sap/trans/tmp/' && 'R'   && p_trk+4(6) && '.' && p_trk(3).
  ELSE.
    p_file1 = '/usr/sap/trans/data/' && 'R'   && p_trk+4(6) && '.' && p_trk(3).
  ENDIF.
  p_file2 =  p_path && '\' && 'R' && p_trk+4(6)  && '.'  &&  p_trk(3).

  gv_filename   = p_file2.
  gv_filelength = l_orln.
**从本地获取文件
  PERFORM get_file_from_pc TABLES l_data_tab
                         USING  gv_filename 'BIN'
                         CHANGING gv_filelength.
  l_orln = gv_filelength.
* count lines in rawdata table
*上传到服务器
  DESCRIBE TABLE l_data_tab LINES l_lines.
  PERFORM put_file_to_appl TABLES l_data_tab
                              USING p_file1
                              CHANGING l_orln l_lines.
ENDFORM.
*&---------------------------------------------------------------------*
*& Form FRM_COMP
*&---------------------------------------------------------------------*
*& text
*&---------------------------------------------------------------------*
*& -->  p1        text
*& <--  p2        text
*&---------------------------------------------------------------------*
FORM frm_comp .
  DATA: lt_infos TYPE stms_wbo_requests.
  DATA:lt_requests  TYPE  stms_tr_requests.
  DATA: lt_e070 TYPE HASHED TABLE OF e070 WITH UNIQUE KEY trkorr.
  DATA: lt_comp TYPE ty_comp_tab.
  APPEND VALUE #( sysnam = sy-sysid trkorr = p_trk ) TO lt_requests.
  CALL FUNCTION 'TMS_MGR_READ_TRANSPORT_REQUEST'
    EXPORTING
      iv_request                 = 'SOME'
*     IV_TARGET_SYSTEM           =
*     IV_DOCU_ONLY               =
*     IV_HEADER_ONLY             =
*     IV_MONITOR                 = 'X'
*     IV_VERBOSE                 =
*     IS_QUEUE                   =
      it_requests                = lt_requests
    IMPORTING
      et_request_infos           = lt_infos
    EXCEPTIONS
      read_config_failed         = 1
      table_of_requests_is_empty = 2
      system_not_available       = 3
      OTHERS                     = 4.
  LOOP AT lt_infos INTO DATA(ls_infos).
    REFRESH lt_comp.
    PERFORM frm_in_e071 USING ls_infos-e071[] CHANGING lt_comp.
    APPEND LINES OF lt_comp TO gt_comp.
  ENDLOOP.
ENDFORM.

FORM frm_in_e071 USING it_e071 TYPE e071tab CHANGING rt_data TYPE ty_comp_tab.
*  DATA: BEGIN OF ls_obj,
*          pgmid    TYPE  pgmid,
*          object   TYPE  trobjtype,
*          obj_name TYPE  trobj_name,
*        END OF ls_obj.
*  DATA: lt_obj LIKE HASHED TABLE OF ls_obj WITH UNIQUE KEY pgmid object obj_name.
*  DATA: ls_data TYPE zscr_e071.
**对于传输请求中的对象, 检查在系统表E071中是否存在.
**有些对象,类型不通,但是执行一致 比如 LIMU  REPS ZTS_CHANGE_REQUEST 指报表源代码   R3TR PROG ZTS_CHANGE_REQUEST指程序 .二者都指向同一个程序
*  SELECT DISTINCT a~pgmid,a~object,a~obj_name
*    FROM e071 AS a INNER JOIN @it_e071 AS b ON b~pgmid = a~pgmid AND b~object = a~object AND b~obj_name = a~obj_name
*      WHERE a~trkorr <> b~trkorr  "该请求的对象不获取
*  INTO CORRESPONDING FIELDS OF TABLE @lt_obj.
*  LOOP AT it_e071 INTO DATA(ls_e071).
*    CLEAR ls_data.
*    MOVE-CORRESPONDING ls_e071 TO ls_data.
*    READ TABLE lt_obj TRANSPORTING NO FIELDS WITH TABLE KEY pgmid = ls_e071-pgmid  object = ls_e071-object obj_name = ls_e071-obj_name.
*    IF sy-subrc = 0.
*      ls_data-in_e071 = 'X'.
*    ENDIF.
*    APPEND ls_data TO rt_data.
*  ENDLOOP.
ENDFORM.
*&---------------------------------------------------------------------*
*& Form FRM_COMP_ALV
*&---------------------------------------------------------------------*
*& text
*&---------------------------------------------------------------------*
*& -->  p1        text
*& <--  p2        text
*&---------------------------------------------------------------------*
FORM frm_comp_alv .
*  快速alv显示一个内表的内容.
  DATA go_alv TYPE REF TO cl_salv_table.
  TRY.
      cl_salv_table=>factory(
        IMPORTING
          r_salv_table = go_alv
        CHANGING
          t_table      = gt_comp[] ).
    CATCH cx_salv_msg.
  ENDTRY.
*   go_alv->display( ).
  DATA: lr_functions TYPE REF TO cl_salv_functions_list.
  lr_functions = go_alv->get_functions( ).
  lr_functions->set_all( 'X' ).
*
*... set the columns technical
*优化宽度
  DATA: lr_columns TYPE REF TO cl_salv_columns_table,
        lr_column  TYPE REF TO cl_salv_column_table.

  lr_columns = go_alv->get_columns( ).
  lr_columns->set_optimize( 'X' ).
*设置字段描述
  DEFINE  set_text.
    TRY.
        lr_column ?= lr_columns->get_column( &1 ).
        lr_column->set_short_text(  &2 ).
        lr_column->set_medium_text( &2 ).
        lr_column->set_long_text( &2 ).
      CATCH cx_salv_not_found.                          "#EC NO_HANDLER
    ENDTRY.
  END-OF-DEFINITION.
*  TRY.
*      lr_column ?= lr_columns->get_column( 'BNAME' ).
*      lr_column->set_short_text( '姓名-测试' ).
*      lr_column->set_medium_text( '姓名-测试' ).
*      lr_column->set_long_text( '姓名-测试' ).
*    CATCH cx_salv_not_found.                            "#EC NO_HANDLER
*  ENDTRY.
  set_text 'IN_E071' '系统中存在标记'.
*  DATA: l_grid TYPE REF TO cl_gui_alv_grid,
*            lv_layout TYPE lvc_s_layo.
*
*  IF go_alv IS BOUND.
*    go_alv->set_screen_popup(
*      start_column = 10
*      end_column  = 150
*      start_line  = 5
*      end_line    = 20 ).
*... 设置抬头标题
  DATA: lr_display_settings TYPE REF TO cl_salv_display_settings,
        l_title             TYPE lvc_title.
  DATA: lv_lines TYPE i.
  lv_lines = lines( gt_comp ).
  l_title = '请求中的对象清单,对于E071中存在的, 会用导入的请求号生成一个版本,条目数' && lv_lines.
  lr_display_settings = go_alv->get_display_settings( ).
  lr_display_settings->set_list_header( l_title ).
  go_alv->display( ).
*  ENDIF.
ENDFORM.
*&---------------------------------------------------------------------*
*& Form FRM_ADDB
*&---------------------------------------------------------------------*
*&---------------------------------------------------------------------*
*& Form FRM_VER
*&---------------------------------------------------------------------*
*& text
*&---------------------------------------------------------------------*
*& -->  p1        text
*& <--  p2        text
*&---------------------------------------------------------------------*
FORM frm_ver .
  DATA: ls_e071 TYPE e071.
  DATA: lv_ver TYPE vrsd-versno.
  "该内容传递到函数TRINT_CHECK_LOCKS 中, 给对象一个锁标记,及锁定的请求号, 这些信息会写入对象的临时版本中
  EXPORT p_trk = p_trk TO MEMORY ID 'ZFORCE_SAVE_VERSN'.
  DATA: lt_vrso TYPE TABLE OF vrso.
  DATA: ls_ko100 TYPE ko100.

  LOOP AT gt_comp ASSIGNING FIELD-SYMBOL(<fs_comp>) WHERE in_e071 = 'X'.
    ls_e071-pgmid  = <fs_comp>-pgmid.
    ls_e071-object = <fs_comp>-object.
    ls_e071-obj_name = <fs_comp>-obj_name.
    REFRESH lt_vrso.
    "对于程序对象 比如 R3TR PROG  ,需要获取子对象 LIMU REPS 写入版本.
    CALL FUNCTION 'SVRS_RESOLVE_E071_OBJ'
      EXPORTING
        e071_obj = ls_e071
      TABLES
        obj_tab  = lt_vrso
*     EXCEPTIONS
*       NOT_VERSIONABLE       = 1
*       OTHERS   = 2
      .
    IF sy-subrc <> 0.
* Implement suitable error handling here
    ENDIF.
    IF lt_vrso IS INITIAL.
      CLEAR lv_ver.
      CALL FUNCTION 'SVRS_AFTER_CHANGED_ONLINE_NEW'
        EXPORTING
          e071_entry              = ls_e071
*         STATUS                  = 'A'
        IMPORTING
          version_new             = lv_ver
        EXCEPTIONS
          non_versionable_objtype = 1
          no_tadir_entry          = 2
          object_not_found        = 3
          object_not_locked       = 4
          OTHERS                  = 5.
      <fs_comp>-versn = lv_ver.
    ELSE.
      LOOP AT lt_vrso INTO DATA(lw_vrso).

        CALL FUNCTION 'TR_GET_PGMID_FOR_OBJECT'
          EXPORTING
            iv_object      = lw_vrso-objtype
          IMPORTING
            es_type        = ls_ko100
          EXCEPTIONS
            illegal_object = 1
            OTHERS         = 2.
        IF sy-subrc = 0.
          ls_e071-pgmid  = ls_ko100-pgmid.
          ls_e071-object = ls_ko100-object.
          ls_e071-obj_name = <fs_comp>-obj_name.
          CALL FUNCTION 'SVRS_AFTER_CHANGED_ONLINE_NEW'
            EXPORTING
              e071_entry              = ls_e071
*             STATUS                  = 'A'
            IMPORTING
              version_new             = lv_ver
            EXCEPTIONS
              non_versionable_objtype = 1
              no_tadir_entry          = 2
              object_not_found        = 3
              object_not_locked       = 4
              OTHERS                  = 5.
        ENDIF.
      ENDLOOP.
    ENDIF.
  ENDLOOP.
ENDFORM.
