*&---------------------------------------------------------------------*
*& Report ZGEN_R3TRANS_CTRL
*&---------------------------------------------------------------------*
*&

REPORT zgen_r3trans_ctrl NO STANDARD PAGE HEADING.

*----------------------------------------------------------------------
* 选择屏幕
*----------------------------------------------------------------------
PARAMETERS: p_trkorr TYPE trkorr OBLIGATORY,   " 传输请求号
            p_client TYPE sy-mandt DEFAULT sy-mandt, " 目标客户端
            p_path   TYPE string OBLIGATORY LOWER CASE.  " 控制文件保存路径

PARAMETERS: p_tab RADIOBUTTON GROUP ra1,
            p_fil RADIOBUTTON GROUP ra1 DEFAULT 'X'.
*----------------------------------------------------------------------
* 内表定义
*----------------------------------------------------------------------
TYPES: BEGIN OF ty_obj,
         pgmid    TYPE e071-pgmid,
         object   TYPE e071-object,
         obj_name TYPE e071-obj_name,
         objfunc  TYPE e071k-objfunc,
         sel      TYPE abap_bool,
       END OF ty_obj.
TYPES: ty_obj_tab TYPE TABLE OF ty_obj.
DATA: lt_obj TYPE STANDARD TABLE OF ty_obj,
      ls_obj TYPE ty_obj.
DATA: gt_raw TYPE ty_obj_tab.
*----------------------------------------------------------------------
* 读取传输请求对象:
*----------------------------------------------------------------------
CASE 'X'.
  WHEN p_tab.  "从表中读取
    PERFORM frm_from_tab TABLES gt_raw.
  WHEN p_fil.  "从文件中读取
    PERFORM frm_from_fil TABLES gt_raw.
ENDCASE.

PERFORM frm_dia_process.

IF gt_raw[] IS INITIAL.
  MESSAGE '未找到传输请求或无对象' TYPE 'E'.
ENDIF.

" 去重并准备选择标志
DELETE ADJACENT DUPLICATES FROM gt_raw COMPARING pgmid object obj_name objfunc.
LOOP AT gt_raw INTO DATA(ls_raw).
  MOVE-CORRESPONDING ls_raw TO ls_obj.
  ls_obj-sel = abap_false.
  APPEND ls_obj TO lt_obj.
ENDLOOP.

FORM frm_dia_process .
* ALV输出.

  DATA: lv_repid LIKE sy-repid.
  DATA: lv_title TYPE lvc_title.
  DATA: ls_variant TYPE disvariant.  "用来定义每个ALV的变式指针
  DATA: lv_tabix TYPE sy-tabix.
  DATA: lv_layout TYPE slis_layout_alv.
  DATA: lv_glay       TYPE lvc_s_glay.
  DATA: lt_fields_ALL TYPE slis_t_fieldcat_alv .
  DATA: lt_fields TYPE slis_t_fieldcat_alv .
  FIELD-SYMBOLS: <fs_fields> TYPE LINE OF slis_t_fieldcat_alv.
  DATA: lv_lines(10).
  lv_layout-box_fieldname = 'SEL'.   "选择字段
  lv_layout-colwidth_optimize = 'X'. "优化宽度
  lv_layout-zebra             = 'X'. "隔行不同颜色
  lv_repid = sy-repid.                "设置调用程序名称
*抬头标题显示总条目数
  lv_lines = lines( gt_raw[] ).
  CONDENSE lv_lines.

*  lv_title = '总条目数:' && lv_lines && '    总数量:' && lv_menge && '    总金额:' && lv_kbetr .
  lv_title = TEXT-t01 && lv_lines.

*定义ALV的调用标记,ALV多处调用时,为了避免变式相互干扰,必须设置hangle.
  ls_variant-report = sy-repid.
  ls_variant-handle = '0001'.
*通过结构获取字段清单
  CALL FUNCTION 'REUSE_ALV_FIELDCATALOG_MERGE'
    EXPORTING
      i_structure_name       = 'E071'
    CHANGING
      ct_fieldcat            = lt_fields_ALL[]
    EXCEPTIONS
      inconsistent_interface = 1
      program_error          = 2
      OTHERS                 = 3.
*删除不需要显示的字段.

*调整部分字段属性
  LOOP AT lt_fields_all INTO DATA(ls_f).
    CASE ls_f-fieldname .
      WHEN 'PGMID' OR 'OBJECT' OR 'OBJ_NAME'.
        APPEND ls_f TO lt_fields.
    ENDCASE.
  ENDLOOP.
  REFRESH lt_fields_all.
  CALL FUNCTION 'REUSE_ALV_FIELDCATALOG_MERGE'
    EXPORTING
      i_structure_name       = 'E071K'
    CHANGING
      ct_fieldcat            = lt_fields_ALL[]
    EXCEPTIONS
      inconsistent_interface = 1
      program_error          = 2
      OTHERS                 = 3.
*删除不需要显示的字段.

*调整部分字段属性
  LOOP AT lt_fields_all INTO ls_f.
    CASE ls_f-fieldname .
      WHEN 'OBJFUNC' .
        APPEND ls_f TO lt_fields.
    ENDCASE.
  ENDLOOP.

  APPEND VALUE #( fieldname = 'SEL' )
    TO lt_fields.

*调用函数显示ALV.
  CALL FUNCTION 'REUSE_ALV_GRID_DISPLAY'
    EXPORTING
      i_callback_program       = lv_repid
      i_callback_pf_status_set = 'FRM_SET_PF'    "传入设置界面的FORM名称
      i_callback_user_command  = 'FRM_USER_COM'  "传入响应按钮的FORM名称
      i_grid_title             = lv_title
      i_grid_settings          = lv_glay
      is_layout                = lv_layout
      it_fieldcat              = lt_fields[]
*     it_excluding             = lt_excluding[]
*     gt_events                = gt_events[]
*     i_screen_end_column      = 2
      i_save                   = 'A'
      is_variant               = ls_variant
    TABLES
      t_outtab                 = gt_raw.

ENDFORM.                    " DIA_PROCESS
*&---------------------------------------------------------------------*
*&      Form  set_pf
*&---------------------------------------------------------------------*
*       text
*----------------------------------------------------------------------*
*      -->EXTAB      text
*----------------------------------------------------------------------*
FORM frm_set_pf USING  extab TYPE slis_t_extab.

  SET PF-STATUS 'LIST_FULL' .

ENDFORM.                    "set_pf
*&---------------------------------------------------------------------*
*&      Form  user_com
*&---------------------------------------------------------------------*
*       text
*----------------------------------------------------------------------*
*      -->R_UCOMM      text
*      -->RS_SELFIELD  text
*----------------------------------------------------------------------*
FORM frm_user_com USING r_ucomm LIKE sy-ucomm
                  rs_selfield TYPE slis_selfield.


  DATA: lv_repid LIKE sy-repid,
        lv_title TYPE lvc_title.
  DATA: lv_tabix LIKE sy-tabix.
  DATA:fieldname TYPE slis_fieldname.
  DATA: lv_con(1) ."继续处理标记.

  rs_selfield-refresh = 'X'.

*处理自定义按钮.
  CASE r_ucomm.

    WHEN 'GENERATE'.
      PERFORM save_control_file.
      MESSAGE '控制文件已生成' TYPE 'S'.

  ENDCASE.
ENDFORM.                    "user_com


FORM frm_from_tab TABLES it_raw TYPE ty_obj_TAB.
  SELECT a~pgmid, a~object, a~obj_name, b~objfunc
  FROM e071 AS a
  INNER JOIN e071k AS b
    ON a~trkorr = b~trkorr
   AND a~pgmid  = b~pgmid
   AND a~object = b~object
   AND a~obj_name = b~objname
  INTO TABLE @It_raw
 WHERE a~trkorr = @p_trkorr.
ENDFORM.

FORM frm_from_fil TABLES it_raw TYPE ty_obj_TAB.
  DATA: lt_infos TYPE stms_wbo_requests.
  DATA:lt_requests  TYPE  stms_tr_requests.
  DATA: lt_e070 TYPE HASHED TABLE OF e070 WITH UNIQUE KEY trkorr.
  DATA: ls_raw TYPE ty_obj.

  APPEND VALUE #( sysnam = sy-sysid trkorr = p_trkorr ) TO lt_requests.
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
    LOOP AT ls_infos-e071 INTO DATA(ls_e071).
      MOVE-CORRESPONDING ls_e071 TO ls_raw.
      APPEND ls_raw TO it_raw.
    ENDLOOP.
  ENDLOOP.
ENDFORM.
*----------------------------------------------------------------------
* 生成控制文件
*----------------------------------------------------------------------
FORM save_control_file.
  DATA: lv_fullpath TYPE string,
        lv_line     TYPE string.

  lv_fullpath = p_path.

  OPEN DATASET lv_fullpath FOR OUTPUT IN TEXT MODE ENCODING DEFAULT.
  IF sy-subrc <> 0.
    MESSAGE '无法打开文件路径' TYPE 'E'.
  ENDIF.

  " 写文件头
  lv_line = '# R3trans Control File - Generated by ZGEN_R3TRANS_CTRL'.
  TRANSFER lv_line TO lv_fullpath.
  lv_line = |export|.
  TRANSFER lv_line TO lv_fullpath.
  lv_line = |client = { p_client }|.
  TRANSFER lv_line TO lv_fullpath.
  lv_line = |file = /usr/sap/trans/data/{ p_trkorr+4(6) }.{ sy-sysid }|.
  TRANSFER lv_line TO lv_fullpath.
  lv_line = ''.
  TRANSFER lv_line TO lv_fullpath.
  lv_line = 'select'.
  TRANSFER lv_line TO lv_fullpath.

  LOOP AT lt_obj INTO ls_obj WHERE sel = abap_true.
    lv_line = |{ ls_obj-pgmid } { ls_obj-object } { ls_obj-obj_name } { ls_obj-objfunc }|.
    TRANSFER lv_line TO lv_fullpath.
  ENDLOOP.

  CLOSE DATASET lv_fullpath.
ENDFORM.
